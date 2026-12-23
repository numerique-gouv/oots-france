# Deliberately not an EbmsError: that family drives a 422 back to the French
# service provider, and a JWKS answered as a maintenance page — or published
# empty — is not their doing.
class UnusableKeySetError < StandardError
end
