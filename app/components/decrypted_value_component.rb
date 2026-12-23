class DecryptedValueComponent < ViewComponent::Base
  # A value that renders as a block cannot sit in the inline wrapper: `<span>`
  # takes phrasing content only, and a folded document is a `<div>`.
  def initialize(block: false)
    @block = block
    super()
  end

  def tag_name = @block ? :div : :span

  def modifier = ('decrypted-value--block' if @block)

  def label = t('components.decrypted_value.label')
end
