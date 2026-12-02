module DeclarationKeeping
  # A French procedure and the requirements it rests on, new or revised; its
  # jurisdiction is France's (R-LCM-SUB-S070).
  class SaveProcedure < Gesture
    private

    def keep
      procedure = context.procedure || Declared::ReferenceFramework.new(identifier: uuid.next, country: Declaration::COUNTRY)
      procedure.update!(**revised(procedure))
      context.procedure = procedure
    end

    def revised(procedure)
      attributes = context.attributes
      {
        procedure_code: attributes[:procedure_code], titles: procedure.titles.merge(attributes[:titles]).compact_blank,
        requirements: attributes[:requirements].map { |identifier| requirement!(identifier) },
      }
    end
  end
end
