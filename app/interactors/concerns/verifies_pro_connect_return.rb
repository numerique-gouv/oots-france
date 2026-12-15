# The return from ProConnect, from the authorization code to the claims of the
# agent it identifies, verified: what the console and the service provider's
# space share before each decides what the agent may open. Every check refuses
# the whole sign-in, as `sign_in_failed`: a return that does not verify opens
# nothing.
#
# The including interactor names the `entrance` it serves, and rescues
# `ProConnectError` and `Faraday::Error` into `refuse`.
module VerifiesProConnectReturn
  private

  # The UserInfo claims, once the `state`, the code, the ID Token and the
  # address have all been checked.
  def verified_claims
    check_state
    refuse_announced_refusal

    userinfo = granted_userinfo(client.exchange(context.code))
    check_same_person(verified_id_token, userinfo)
    check_email(userinfo)

    userinfo
  end

  def granted_userinfo(tokens)
    context.id_token = tokens.fetch('id_token')

    token.userinfo_claims(*client.userinfo(tokens.fetch('access_token')))
  end

  def verified_id_token = token.id_token_claims(context.id_token, nonce: expected[:nonce])

  def client
    context.client ||= ProConnectClient.new(instance: context.instance, entrance:,
      redirect_uri: PublicAddress.pro_connect_sign_in(entrance))
  end

  def token = context.token ||= ProConnectToken.new(client:)

  def expected = context.expected.to_h.symbolize_keys

  # ProConnect sends the browser back with `error` in place of `code` when it
  # declines, with the departure's `state`: the reason is read only once that
  # `state` is checked, and goes to the log as it stands.
  # https://datatracker.ietf.org/doc/html/rfc6749#section-4.1.2.1
  def refuse_announced_refusal
    return if context.announced_error.blank?

    refuse(I18n.t('interactors.verifies_pro_connect_return.refused_by_provider',
      error: context.announced_error, description: context.error_description.to_s))
  end

  # Absent or different, it is a return nothing in this session asked for.
  def check_state
    return if expected[:state].present? &&
              ActiveSupport::SecurityUtils.secure_compare(expected[:state].to_s, context.state.to_s)

    refuse(I18n.t('interactors.verifies_pro_connect_return.unexpected_state'))
  end

  # « The sub Claim in the UserInfo Response MUST be verified to exactly match
  # the sub Claim in the ID Token; if they do not match, the UserInfo Response
  # values MUST NOT be used. »
  # https://openid.net/specs/openid-connect-core-1_0.html#UserInfoResponse
  def check_same_person(claims, userinfo)
    return if claims['sub'].present? && claims['sub'] == userinfo['sub']

    refuse(I18n.t('interactors.verifies_pro_connect_return.subjects_differ'))
  end

  def check_email(userinfo)
    address = userinfo['email']
    return if address.is_a?(String) && address.present?

    refuse(I18n.t('interactors.verifies_pro_connect_return.no_email'))
  end

  def refuse(reason) = fail_with_error(:sign_in_failed, errors: [reason])
end
