ACCESS_POINTS_PATH = '/admin/common_services/access_points'.freeze

# The blocks of the page, as either browser reads them: the HTTP client of the
# end-to-end scenarios, or the headless browser of the `@javascript` ones.
def access_point_block(party)
  return page.find('.access-point', text: party) unless @browser

  Nokogiri::HTML(@browser.body).css('.access-point')
    .find { |candidate| candidate.at_css('.access-point__name')&.text == party }
end

# The country of each party is the code its name carries, under the scheme
# that says it: `AP_EL_01` is Greek.
def stubbed_gateway(*parties)
  base = 'http://domibus:8080/domibus'
  allow(Settings).to receive_messages(domibus_base_url: base, domibus_password: 'secret')
  stub_code_list(countries: { 'AT' => 'Autriche (l’)', 'EL' => 'Grèce (la)', 'IT' => 'Italie (l’)' })

  pmode_parties = parties.map do |party|
    { name: party, endpoint: 'https://as4.oots.example.eu/domibus/services/msh',
      identifiers: [{ partyId: party,
                      partyIdType: { value: "urn:oasis:names:tc:ebcore:partyid-type:unregistered:#{party[3, 2]}" } }] }
  end
  stub_request(:get, "#{base}/ext/party").with(query: hash_including({}))
    .to_return(body: pmode_parties.to_json, headers: { 'Content-Type' => 'application/json' })
  stub_request(:get, "#{base}/ext/truststore/entries")
    .to_return(body: [].to_json, headers: { 'Content-Type' => 'application/json' })
end

Étantdonné("une passerelle doublée dont le PMode déclare le point d'accès {string}") do |party|
  stubbed_gateway(party)
end

Étantdonné("une passerelle doublée dont le PMode déclare les points d'accès {string} et {string}") do |first, second|
  stubbed_gateway(first, second)
end

Étantdonné("une passerelle doublée dont le PMode déclare les points d'accès {string}, {string} et {string}") do |*parties|
  stubbed_gateway(*parties)
end

Quand("l'administrateur ouvre la page des points d'accès") do
  next @browser.visit(ACCESS_POINTS_PATH) if @browser

  visit ACCESS_POINTS_PATH
  # A mark on the window, which a reload would wipe: what lets a later step say
  # the page did not reload.
  page.execute_script('window.pageNonRechargee = true')
  # Every block taken out of the list, moved or replaced: what lets a later step
  # say which blocks moved.
  page.execute_script(<<~JS)
    window.movedBlocks = []
    new MutationObserver((records) => records.forEach((record) =>
      record.removedNodes.forEach((node) => node.dataset && window.movedBlocks.push(node.dataset.party))
    )).observe(document.querySelector('.access-points'), { childList: true })
  JS
end

Quand("il teste le point d'accès {string}") do |party|
  next @browser.submit_to('/admin/common_services/connectivity_tests', party: party) if @browser

  access_point_block(party).click_button(I18n.t('admin.common_services.access_points.index.test'))
end

Quand("il teste tous les points d'accès") do
  click_button I18n.t('admin.common_services.access_points.index.test_all')
end

Alors("le point d'accès {string} affiche {string}, sans bouton de test") do |party, outcome|
  block = access_point_block(party)

  # The DSFR badge upper-cases what it says, on screen and nowhere else.
  expect(block).to have_css('.fr-badge', text: /\A#{Regexp.escape(outcome)}\z/i)
  expect(block).to have_no_button(I18n.t('admin.common_services.access_points.index.test'))
  expect(block['aria-busy']).to eq('true')
end

# The click that records the `ConnectivityTest` is served a moment after the
# step that made it.
def recorded_test(party)
  wait_until("Aucun test de connectivité enregistré pour #{party} : le clic n'a pas été servi.") do
    ConnectivityTest.exists?(party_name: party)
  end
  ConnectivityTest.find_by!(party_name: party)
end

# The verdict as `ConnectivityTesting::ReadVerdict` records it: what follows is
# the page noticing, which is the subject here.
Quand("la France lit dans la passerelle que le point d'accès {string} a acquitté le test") do |party|
  recorded_test(party).acknowledged!
end

Quand("la France lit dans la passerelle que le point d'accès {string} est en échec") do |party|
  recorded_test(party).failed!(nil)
end

def page_not_reloaded
  expect(page.evaluate_script('window.pageNonRechargee')).to be(true)
end

Alors("le point d'accès {string} affiche {string}, sans que la page se soit rechargée") do |party, outcome|
  expect(access_point_block(party)).to have_css('.fr-badge', text: /\A#{Regexp.escape(outcome)}\z/i)
  page_not_reloaded
end

# The gateway notifies nothing about a test message: its verdict is read by
# jobs, so the page is opened again until it says it.
Alors("la page des points d'accès affiche {string} pour {string}") do |outcome, party|
  poll_until("la ligne de #{party} affiche « #{outcome} »") do
    @browser.visit(ACCESS_POINTS_PATH)

    access_point_block(party)&.at_css('.fr-badge')&.text.to_s.strip == outcome
  end
end

# Capybara waits for an element, not for an order: the blocks are read again
# until they stand as expected.
def names_in_order
  page.document.synchronize do
    names = page.all('.access-point__name').map(&:text)
    raise Capybara::ExpectationNotMet, "Les points d'accès se lisent #{names.join(', ')}" unless yield(names)
  end
end

Alors("le point d'accès {string} précède {string}") do |first, second|
  names_in_order do |names|
    ranks = [names.index(first), names.index(second)]
    ranks.all? && ranks.first < ranks.last
  end
end

Alors("les points d'accès se lisent {string}, {string} et {string}") do |*expected|
  names_in_order { |names| names == expected }
end

Alors("la page ne s'est pas rechargée") do
  page_not_reloaded
end

# A property set on the element in the browser: it survives the element being
# moved, not the element being replaced by another.
Quand("une marque est posée sur le bloc du point d'accès {string}") do |party|
  page.execute_script('arguments[0].mark = true', access_point_block(party))
end

Alors("seul le bloc du point d'accès {string} s'est déplacé") do |party|
  expect(page.evaluate_script('window.movedBlocks')).to eq([party])
end

Alors("le bloc du point d'accès {string} porte encore la marque") do |party|
  expect(page.evaluate_script('arguments[0].mark === true', access_point_block(party))).to be(true)
end

Alors("le bloc du point d'accès {string} porte {string} à {string}") do |party, attribute, value|
  expect(access_point_block(party)[attribute]).to eq(value)
end

Alors("le bloc du point d'accès {string} porte {string} à {string}, et plus {string}") do |party, attribute, value, removed|
  block = access_point_block(party)

  expect(block[attribute]).to eq(value)
  expect(block[removed]).to be_nil
end
