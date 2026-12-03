module Demo
  # What both calls carrying a token send: a JSON body, and the token in
  # `Authorization: Bearer`, the one place the contract reads it from.
  module ContractHeaders
    def self.call(token) = { 'Content-Type' => 'application/json', 'Authorization' => "Bearer #{token}" }
  end
end
