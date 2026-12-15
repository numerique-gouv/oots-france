# The documents page of the demonstration in the end-to-end scenarios, as a
# browser plays it: its request cards are frames of another origin, driven by
# scripts, which `DemoBrowser` — an HTTP client — cannot play. Chromium plays
# them against the live stack, on the session the walk opened: `DemoBrowser`
# hands its cookies over each time Chromium asks for the page, since the walk
# itself — the identification, the preview space, the way back — stays with it
# and may have rewritten them.
#
# No Capybara server: the stack serves the page, at `OOTS_FRANCE_URL`, and the
# card from the loop address beside it (`Demo::CardOrigin`).
module LiveCardPage
  CARD_FRAME = 'oots-request-card iframe'.freeze

  # What the stack may take: the card reads the real directories, and the
  # correspondent answers over the real gateway.
  PATIENCE = 120

  # The documents page in Chromium, asked for again where `again` says so or
  # where the browser stands elsewhere: a choice made in a card holds only
  # until the page is asked for again.
  def live_documents_page(again: false)
    open_live_browser unless @live_browser
    documents = adresse_de_la_demarche('documents')
    return if !again && !@live_page_stale && URI(page.current_url).path == documents

    @live_page_stale = false
    hand_over_cookies
    visit documents
    expect(page).to have_css(CARD_FRAME, minimum: 1, wait: PATIENCE)
  end

  # Said by a step that changed the page with `DemoBrowser`.
  def live_page_stale! = @live_page_stale = true

  # The frame of the card whose title the scenario names, once loaded.
  def within_live_card(title, &)
    frame = live_frames.find { |candidate| within_frame(candidate) { live_card_title == title } } ||
            raise(ArgumentError, "Aucune carte « #{title} » dans la page des justificatifs : #{page.html}")

    within_frame(frame, &)
  end

  # What every card of the page says, as a reader sees it.
  def live_cards_text = live_frames.map { |frame| within_frame(frame) { page.text } }.join("\n")

  def live_frames
    all(CARD_FRAME, minimum: 1, wait: PATIENCE).each do |frame|
      within_frame(frame) { expect(page).to have_css('.requirement-card', wait: PATIENCE) }
    end
  end

  # Inside a frame, the cards' documents carried by Nokogiri, to be read as
  # `DemoBrowser` reads its pages.
  def live_card_document = Nokogiri::HTML(page.html)

  private

  def live_card_title
    live_card_document.at_css('.requirement-card .fr-card__title')&.then { seen(it) }
  end

  def open_live_browser
    Capybara.current_driver = :cuprite
    Capybara.run_server = false
    Capybara.app_host = procedure_url
    @live_browser = true
  end

  def hand_over_cookies
    host = URI(procedure_url).host
    page.driver.browser.cookies.clear
    @navigateur.cookies.each do |name, value|
      page.driver.browser.cookies.set(name:, value:, domain: host, path: '/', httponly: true)
    end
  end
end

World(LiveCardPage)

After('@bout_en_bout') do
  next unless @live_browser

  Capybara.reset_sessions!
  Capybara.use_default_driver
  Capybara.run_server = true
  Capybara.app_host = nil
end
