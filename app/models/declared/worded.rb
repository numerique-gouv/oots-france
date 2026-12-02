module Declared
  # What a page calls a declared object, in the language it is read in where
  # the object carries it — `Described` makes the same choice for what the
  # directories publish.
  module Worded
    def self.pick(wordings)
      languages = Described.preferred_languages
      wordings[(languages & wordings.keys).first || wordings.keys.first]
    end
  end
end
