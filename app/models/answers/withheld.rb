module Answers
  # Chapter 4.9 §3: « the Data Service shall not provide an evidence response
  # […] before the user has decided ».
  Withheld = Data.define do
    include Answer

    def withheld? = true

    def envelope = nil

    def record(*, **) = nil

    def settle(_exchange) = nil
  end
end
