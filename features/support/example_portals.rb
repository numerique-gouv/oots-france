# The two portals of the example procedures (OOTS-408, OOTS-409), and what a
# scenario types into each: the steps walk whichever `@example_portal` names,
# the delivered one unless a step chose the other.
ExamplePortal = Data.define(:root, :entrance, :form_class, :profession, :street, :postal_code, :city) do
  def form_path = "#{root}/formulaire"

  def submitted_path = "#{root}/dossier-depose"

  # The id Rails gives the field of `attribute`, under the form's own key.
  def field(attribute) = "#{form_class.model_name.param_key}_#{attribute}"

  def profession_label = I18n.t("demonstration.#{entrance.name}.professions.#{profession}")

  def title = I18n.t("demonstration.#{entrance.name}.title")
end

DELIVERED_PORTAL = ExamplePortal.new(root: '/demonstration/diplome-etranger', entrance: Demo::Entrance::EXAMPLE,
  form_class: ExampleApplicationForm, profession: 'nurse', street: '20 avenue de Ségur', postal_code: '75007',
  city: 'Paris')

BELGIAN_PORTAL = ExamplePortal.new(root: '/demonstration/diplome-francais', entrance: Demo::Entrance::BELGIAN_EXAMPLE,
  form_class: BelgianExampleApplicationForm, profession: 'speech_therapist', street: '1 rue de la Loi',
  postal_code: '1000', city: 'Bruxelles')

module ExamplePortals
  def example_portal = @example_portal || DELIVERED_PORTAL
end

World(ExamplePortals)
