# Two cookies of their own and not the session, because the cookie store bounds each cookie at
# four kibibytes, and the signed ID Token fills a large part of one once encrypted. Written nowhere
# on the server: `Demo::UserIdentity` is personal data.
module DemoIdentityCookie
  extend ActiveSupport::Concern

  COOKIES = ::Demo::Entrance::ALL.flat_map(&:cookies).freeze

  private

  def demo_identity(entrance)
    attributes = cookies.encrypted[entrance.identity_cookie]
    id_token = cookies.encrypted[entrance.id_token_cookie]
    return nil if attributes.nil? || id_token.nil?

    ::Demo::UserIdentity.from_cookie(attributes.merge('id_token' => id_token))
  end

  def keep_demo_identity(identity, entrance)
    keep_encrypted(entrance.identity_cookie, identity.to_cookie.except('id_token'))
    keep_encrypted(entrance.id_token_cookie, identity.id_token)
  end

  def forget_demo_identity(entrance) = entrance.cookies.each { |name| cookies.delete(name) }
end
