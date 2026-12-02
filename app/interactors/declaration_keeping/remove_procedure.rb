module DeclarationKeeping
  class RemoveProcedure < Gesture
    private

    def keep = context.procedure.destroy!
  end
end
