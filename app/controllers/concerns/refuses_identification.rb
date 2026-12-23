module RefusesIdentification
  private

  def refuse_identification(result, version:, procedure:, entrance:)
    back = version && procedure ? demo_path(:home, entrance:, version:, procedure:) : demo_path(:root, entrance:)

    redirect_to back,
      flash: { alert: :"interactors.failures.#{result.error[:key]}", details: result.error[:errors] }
  end
end
