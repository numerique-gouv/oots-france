# A conversation has no record of its own: chapter 4.4 makes it an identifier that several
# exchanges share. Chapter 4.7 gives the identifier for reading the exchanges that name it, the
# only reading that answers « what did this user's session do ? ».
module ReadsConversation
  extend ActiveSupport::Concern

  private

  def read_conversation(conversation_id, test_run:)
    @conversation_id = conversation_id

    @exchanges = Exchange.of_conversation(conversation_id)

    raise ActiveRecord::RecordNotFound if @exchanges.empty?

    @test_run = test_run
    @test_files = TestFiles.new(@exchanges, test_case: test_run.test_case, run: test_run.run)
  end
end
