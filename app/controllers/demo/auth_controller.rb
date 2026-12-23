module Demo
  # Outside `/admin`, so it answers a caller holding no session: OOTS-France reads it as it reads
  # any requester's, and a route the operator's session guarded would refuse it.
  class AuthController < ApplicationController
    def public_keys = render(json: PublicKeySet.new(Settings.demo_signing_key_jwk, use: PublicKeySet::SIGNATURE).to_h)
  end
end
