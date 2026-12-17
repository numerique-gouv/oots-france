FactoryBot.define do
  factory :lcm_submission do
    sequence(:request_id) { |n| format('urn:uuid:aaaaaaaa-0000-4000-8000-%012d', n) }
    state { LcmSubmission::PENDING }
    sent_at { Time.current }
    opened_at { sent_at || Time.current }
    header { '<eb:Messaging/>' }
    message { '<lcm:SubmitObjectsRequest/>' }

    trait :preparing do
      state { LcmSubmission::PREPARING }
      origin { LcmSubmission::EVIDENCE_TYPE }
      request_id { nil }
      sent_at { nil }
      header { nil }
      message { nil }
    end
  end
end
