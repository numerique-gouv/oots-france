require Rails.root.join('spec/support/lcm_responses')

# The gateway a scenario of the default profile publishes through: WebMock on
# the WS plugin, which accepts every submission and, when told to, holds the
# answer of the Lifecycle Management interface for the sweep to collect. The
# jobs the browser queues run here, in the scenario's own process, under the
# `:test` adapter that only queues them.
module LcmGateway
  BASE = 'http://domibus.test/domibus'.freeze

  def stub_lcm_gateway
    allow(Settings).to receive_messages(domibus_base_url: BASE, domibus_password: 'secret', domibus_sender_id: 'AP_FR_01', lcm_party: 'CS-LCM-AP',
      lcm_authority: { id: '13002526500013', type_id: 'urn:cef.eu:names:identifier:EAS:0009' })
    stub_request(:post, ws_plugin('submitMessage')).to_return do |request|
      submitted_request_ids << submitted_request_id(request.body)
      calls_in_order << :submission
      { body: real_envelope('messageSubmission') }
    end
    queued_jobs.clear
  end

  # The success that names the one submission the gateway received, collected
  # by the sweep and handled by the job it queues, as on a deployment.
  def answer_lcm_submission
    stub_request(:post, ws_plugin('listPendingMessages')).to_return(body: real_envelope('pendingMessages'))
    stub_request(:post, ws_plugin('retrieveMessage'))
      .to_return(body: lcm_retrieved_message(lcm_success(submitted_request_ids.sole)))

    CollectPendingMessagesJob.perform_now
    perform_queued(ProcessIncomingMessageJob)
  end

  def perform_queued(job_class)
    jobs, others = queued_jobs.partition { it[:job] == job_class }
    raise "Aucun #{job_class} en file : #{queued_jobs.pluck(:job).inspect}" if jobs.empty?

    queued_jobs.replace(others)
    jobs.each { ActiveJob::Base.execute(it) }
  end

  # What the gateway and the directories were asked, one symbol a call, for a
  # scenario that cares which came first.
  def calls_in_order = @calls_in_order ||= []

  # The `id` of each `SubmitObjectsRequest` the gateway was handed.
  def submitted_request_ids = @submitted_request_ids ||= []

  private

  # Read off the payload of the envelope as it left.
  def submitted_request_id(envelope)
    payload = Nokogiri::XML(envelope).at_xpath('//payload/value').text
    Nokogiri::XML(Base64.decode64(payload)).root['id']
  end

  def ws_plugin(operation) = "#{BASE}/#{DomibusClient::WS_PLUGIN_PATH}/#{operation}"

  def queued_jobs = ApplicationJob.queue_adapter.enqueued_jobs
end

World(LcmResponses, LcmGateway)
