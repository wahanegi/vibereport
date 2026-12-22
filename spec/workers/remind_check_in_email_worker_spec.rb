require 'rails_helper'

RSpec.describe RemindCheckInEmailWorker do
  let!(:user_with_response) { create :user }
  let!(:user_without_response) { create :user }
  let!(:time_period) { create :time_period }
  let!(:emotion) { create :emotion }
  let(:response) { FactoryBot.create(:response, user: user_with_response, time_period:, emotion:, steps: %w[emotion-selection-web]) }
  let!(:fun_question) { create :fun_question, time_period:, user: user_with_response }
  let!(:fun_question_answer) { create :fun_question_answer, fun_question:, user: user_with_response }
  let(:worker) { RemindCheckInEmailWorker.new }
  let(:run_worker) { worker.run_notification }

  before(:each) do
    Faker::UniqueGenerator.clear
    stub_const('ENV', ENV.to_hash.merge('DAY_TO_SEND_FINAL_REMINDER' => Date.current.strftime(DateFormats::DAY_NAME_FULL)))
  end

  describe '.initialize' do
    it 'fetches all users' do
      expect(worker.users).to match_array([user_with_response, user_without_response])
    end
    it 'does not look up the time period yet' do
      expect(TimePeriod).not_to receive(:find_or_create_time_period)

      worker
    end
  end

  describe '#time_period' do
    it 'returns the current time period, creating it when missing' do
      expect(worker.time_period).to eq(TimePeriod.current)
      expect(worker.time_period).to be_present
    end
  end

  describe '#run_notification' do
    before { TimePeriod.where.not(id: time_period.id).destroy_all }

    context 'when there is a current time period' do
      let!(:current_time_period) { create :time_period, start_date: Date.current, end_date: Date.current + 6.days }

      before do
        create :response, user: user_with_response, time_period: current_time_period, emotion:, steps: %w[emotion-selection-web]
      end

      it 'sends the reminder only to users without a check-in' do
        expect { run_worker }.to change { ActionMailer::Base.deliveries.count }.by(1)
        expect(ActionMailer::Base.deliveries.last.to).to contain_exactly(user_without_response.email)
      end
    end

    context 'when there is no current time period' do
      it 'creates the current time period and sends the reminder to every user' do
        expect(TimePeriod.current).to be_nil

        expect { run_worker }.to change(TimePeriod, :count).by(1)
                                                           .and change { ActionMailer::Base.deliveries.count }.by(2)
        expect(TimePeriod.current).to be_present
      end
    end

    context 'when the current time period cannot be found or created' do
      before { allow(TimePeriod).to receive(:find_or_create_time_period).and_return(nil) }

      it 'logs a warning and sends nothing' do
        allow(Rails.logger).to receive(:warn)

        expect { run_worker }.not_to(change { ActionMailer::Base.deliveries.count })
        expect(Rails.logger).to have_received(:warn).with(/RemindCheckInEmailWorker/)
      end
    end

    context 'when today is not the reminder day' do
      before do
        stub_const('ENV', ENV.to_hash.merge('DAY_TO_SEND_FINAL_REMINDER' => Date.tomorrow.strftime(DateFormats::DAY_NAME_FULL)))
      end

      it 'neither creates a time period nor sends emails' do
        expect { run_worker }.not_to(change { [TimePeriod.count, ActionMailer::Base.deliveries.count] })
      end
    end
  end

  describe '#send_remind_email' do
    it 'sends a reminder email to the user' do
      expect(UserEmailMailer).to receive(:auto_remind_checkin).with(user_without_response, time_period).and_call_original
      expect(UserEmailMailer).to_not receive(:auto_remind_checkin).with(user_with_response, time_period).and_call_original

      expect do
        worker.send(:send_reminder_email, user_without_response, time_period)
      end.to change { ActionMailer::Base.deliveries.count }.by(1)

      email = ActionMailer::Base.deliveries.last
      expect(email.to).to include(user_without_response.email)
    end
  end
end
