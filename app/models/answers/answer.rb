module Answers
  # Every answer carries the envelope's *builder* rather than its render: rendering
  # twice would mint a second message identifier.
  module Answer
    # `Refusal` overrides it with a member, an accessor of the class winning over an included
    # module.
    def exception = nil

    def withheld? = false

    private

    def refuse_missing(value, name)
      raise ArgumentError, "#{self.class.name} sans #{name}" if value.nil?
    end
  end
end
