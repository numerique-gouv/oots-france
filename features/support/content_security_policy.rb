# Every violation of the content security policy the browser meets fails the
# scenario: a blocked script or stylesheet changes nothing a step may notice
# until the behaviour it carried is asked for.
#
# The listener reaches Ruby through a binding of Chrome's `Runtime` domain,
# which survives navigations and origins alike, and is installed by
# `Page.addScriptToEvaluateOnNewDocument`: a script the protocol injects is not
# subject to the page's policy, which a `<script>` of ours would be.
class PolicyViolations
  BINDING = 'reportPolicyViolation'.freeze

  LISTENER = <<~JS.freeze
    document.addEventListener('securitypolicyviolation', (event) => {
      #{BINDING}(`${event.effectiveDirective} a bloqué ${event.blockedURI || '(en ligne)'} sur ${event.documentURI}`);
    });
  JS

  def initialize(ferrum_page)
    @seen = Queue.new
    ferrum_page.command('Runtime.addBinding', name: BINDING)
    ferrum_page.on('Runtime.bindingCalled') { |params| @seen << params['payload'] if params['name'] == BINDING }
    ferrum_page.evaluate_on_new_document(LISTENER)
  end

  def verify!
    violations = Array.new(@seen.size) { @seen.pop }
    return if violations.empty?

    raise "La politique de sécurité du contenu a été enfreinte :\n#{violations.uniq.join("\n")}"
  end
end

Before('@javascript') { @policy_violations = PolicyViolations.new(page.driver.browser.page) }
After('@javascript') { @policy_violations&.verify! }
