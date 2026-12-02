FactoryBot.define do
  factory :lcm_submission do
    sequence(:request_id) { |n| format('urn:uuid:aaaaaaaa-0000-4000-8000-%012d', n) }
    state { LcmSubmission::PENDING }
    sent_at { Time.current }
    header { '<eb:Messaging/>' }
    message { '<lcm:SubmitObjectsRequest/>' }
  end
end
