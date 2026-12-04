# The policy every HTML page carries, enforced in every environment. Only the
# deployment's own origin is admitted: the DSFR, the import map and Swagger UI
# are all served from it. The inline scripts `javascript_importmap_tags` writes
# carry the response's nonce; no inline script runs without it.
#
# No `form-action`: the return form of a preview session posts to whatever
# address the correspondent chose, and the only source admitting any such
# address, `https:`, would protect nothing.
#
# GoodJob's dashboard completes only the directives left empty here and keeps
# the nonce generator below, so `/admin/jobs` runs under this same policy.
Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.script_src  :self
    policy.style_src   :self
    # The DSFR stylesheet embeds its icons as `data:` URIs.
    policy.img_src     :self, :data
    policy.font_src    :self
    policy.object_src  :none
    policy.base_uri    :self
  end

  # Random per response rather than the session id Rails suggests: a public page
  # served without a session would otherwise get an empty nonce. `style-src`
  # carries it too: the Turbo of GoodJob's dashboard inserts the `<style>` of its
  # progress bar under the nonce `csp_meta_tag` publishes.
  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src style-src]
end
