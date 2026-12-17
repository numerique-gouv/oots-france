# A requirement the demonstration's documents page offers to add a card for,
# named as the directory names it, in the language it publishes that name in;
# carried when the page already holds its card, which hides its row.
DemoAddableRequirement = Data.define(:uuid, :name, :language, :carried) do
  def self.of(requirement, carried:)
    new(uuid: requirement.uuid, name: requirement.label || requirement.uuid,
      language: requirement.label_language&.downcase, carried:)
  end
end
