# Each key under its `use` and its own `kid` (RFC 7517 §4.2 and §4.5).
class AuthController < ApplicationController
  def public_keys
    render(json: PublicKeySet.document(
      PublicKeySet.new(Settings.private_key_jwk),
      PublicKeySet.new(Settings.delivery_signing_key_jwk, use: PublicKeySet::SIGNATURE),
    ))
  end
end
