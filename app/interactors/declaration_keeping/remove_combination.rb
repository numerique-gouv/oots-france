module DeclarationKeeping
  # A combination withdrawn, with whatever it alone held.
  class RemoveCombination < Gesture
    private

    def keep = Declared::Pruning.new([context.combination]).prune!
  end
end
