# Publishes the public halves of the two keys a service provider deals with:
# the one it encrypts the beneficiary token for, and the one the delivery of
# its evidence is signed with — each under its `use` and its own `kid` (RFC 7517
# §4.2 and §4.5).
class AuthController < ApplicationController
  def cles_publiques
    render(json: PublicKeySet.document(
      PublicKeySet.new(Settings.private_key_jwk),
      PublicKeySet.new(Settings.delivery_signing_key_jwk, use: PublicKeySet::SIGNATURE),
    ))
  end
end
