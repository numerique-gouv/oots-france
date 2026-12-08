# The lines of the application log that turn away a caller of the requester
# contract nothing has authenticated yet, written while the block runs.
module ApplicationLog
  def turned_away_lines
    lines = []
    allow(Rails.logger).to receive(:info).and_wrap_original do |original, *arguments, &block|
      lines << arguments.first if arguments.first.is_a?(String)
      original.call(*arguments, &block)
    end

    yield

    lines.select { |line| line.start_with?(turned_away_prefix) }
  end

  def turned_away_prefix
    LogLine.t('controllers.renders_contract_refusals.turned_away', code: "\u0001", verb: '', path: '', reason: '').split("\u0001").first
  end
end

RSpec.configure { |config| config.include ApplicationLog, type: :request }
