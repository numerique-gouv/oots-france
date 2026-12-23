# On the 1.2 line France mints an exchange identifier for itself at the opening
# and emits it nowhere, the `ExchangeId` property belonging to a 2.0 header
# alone. Without the mark an operator reads, in the console, an identifier they
# would then look for in the gateway and at the correspondent in vain.
class MintedIdentifierComponent < ViewComponent::Base
  def initialize(exchange:)
    @exchange = exchange
    super()
  end

  def render? = @exchange&.minted_identifier?

  def label = t('components.minted_identifier.label')

  def meaning = t('components.minted_identifier.meaning')
end
