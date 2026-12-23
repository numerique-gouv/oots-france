# Rendering happens outside ActionView, so nothing is escaped for us: every
# interpolated value that is not a literal goes through `escape`.
class ApplicationBuilder
  include XmlEscaping

  # Chapter 4.7 §2.6.2 has one exchange keep one version from end to end, so it
  # is decided upstream — by the `ConformsTo` of the access point where France
  # asks, by the request where France answers — and never here.
  attr_reader :specification

  # Read once from the clock: chapter 4.5.2 §2.4 has the `IssueDateTime` slot
  # express « the creation date and time of the referred document », so the
  # document and the slot that dates it cannot each read a clock of their own.
  attr_reader :instant

  # `getutc` and not `utc`, which converts its receiver in place — an instant a
  # builder is handed and does not own, and which raises `FrozenError` when it is
  # frozen, as a clock stopped for a test legitimately is.
  def timestamp = instant.getutc.iso8601(3)

  # ERB gets this method's binding, so a template looks constants up lexically
  # from here and must qualify them — `EbmsHeaderBuilder::SERVICE`, never a bare
  # `SERVICE`. Methods resolve on `self` and need no such care.
  def render = renderer.result(binding)

  # No chapter asks for an order: the Commission's Schematron check of the
  # November 2026 testing event fails when it varies from one message to the
  # next, whatever order a directory returned the wordings in.
  def in_language_order(wordings) = wordings.sort_by { |language, _| language.to_s.upcase }

  protected

  def template_name = raise(NotImplementedError)

  def versioned(stem) = "#{stem}.#{specification.slug}.xml.erb"

  private

  def renderer = @renderer ||= ERB.new(template_path.read, trim_mode: '-')

  def template_path = Rails.root.join('app/templates', template_name)
end
