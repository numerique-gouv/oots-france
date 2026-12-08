# axe-core run in the page the scenario's browser shows, on the WCAG 2.1 rules
# of levels A and AA, and what it finds told one line per offending element.
#
# The gem is here for the `axe.min.js` it ships, and for nothing else: from
# axe-core 4.3 on, its own runner goes through `axe.runPartial` and Selenium's
# windows, frames and timeouts, which Ferrum does not have. The source is
# injected through the DevTools protocol, which the page's content security
# policy does not govern — a `<script>` of ours would be.
class AccessibilityAudit
  # "To run both WCAG 2.0 Level A and Level AA rules, you must specify both"
  # (axe-core, doc/API.md); the 2.1 tags carry only what 2.1 added.
  TAGS = %w[wcag2a wcag2aa wcag21a wcag21aa].freeze

  Violation = Data.define(:rule, :help, :target, :html) do
    def to_s = "#{rule} — #{help} : #{target} #{html}"
  end

  # A run that evaluated no rule at all — an empty document, a tag axe-core
  # does not know — fails like a run that broke, rather than passing for a
  # clean page.
  RUN = <<~JS.freeze
    const done = arguments[arguments.length - 1];
    axe.run(document, { runOnly: { type: 'tag', values: arguments[0] } })
      .then((results) => {
        if (results.passes.length === 0) throw new Error("axe-core n'a évalué aucune règle");
        done(results.violations.flatMap((violation) => violation.nodes.map((node) => ({
          rule: violation.id, help: violation.help, target: node.target.join(' '), html: node.html,
        }))));
      })
      .catch((error) => done({ error: String(error) }));
  JS

  def initialize(page)
    @page = page
  end

  def self.source
    @source ||= File.read(File.join(Gem.loaded_specs.fetch('axe-core-api').full_gem_path, 'node_modules/axe-core/axe.min.js'))
  end

  def violations
    @page.execute_script(self.class.source)
    found = @page.evaluate_async_script(RUN, TAGS)
    raise "axe-core n'a pas audité la page : #{found.inspect}" unless found.is_a?(Array)

    found.map { Violation.new(**it.symbolize_keys) }
  end
end
