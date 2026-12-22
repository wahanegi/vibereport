# == Schema Information
#
# Table name: time_periods
#
#  id         :bigint           not null, primary key
#  due_date   :date
#  end_date   :date
#  slug       :string
#  start_date :date
#  created_at :datetime         not null
#  updated_at :datetime         not null
#
# Indexes
#
#  index_time_periods_on_slug  (slug) UNIQUE
#
require 'rails_helper'

RSpec.describe TimePeriod, type: :model do
  let!(:time_period1) { create :time_period }
  let!(:time_period2) { create :time_period }

  context 'scopes' do
    let!(:teams) { create_list(:team, 3) }
    let!(:users) do
      teams.map { |team| create(:user, teams: [team]) }
    end
    let!(:time_periods) do
      (0...3).map do |index|
        create(:time_period,
               start_date: Date.current + index.weeks,
               end_date: (Date.current + 6.days) + index.weeks,
               due_date: (Date.current + 4.days) + index.weeks)
      end
    end
    let!(:responses) do
      time_periods.map do |time_period|
        create(:response, time_period:, user: users.sample)
      end
    end
    let(:first_team) { teams.first }

    it 'sorts by start_date in descending order' do
      expect(TimePeriod.ordered).to match_array(TimePeriod.order(start_date: :desc))
    end

    it 'joins responses where the user belongs to the team' do
      time_periods_by_team = TimePeriod.joins(responses: { user: :user_teams }).where(user_teams: { team_id: first_team.id })

      expect(TimePeriod.with_responses_by_team(first_team)).to match_array(time_periods_by_team)
    end
  end

  context 'Create multiple factories' do
    it 'multiple factories being instantiated works' do
      expect(create(:time_period)).to be_valid
      expect(create(:time_period)).to be_valid
    end
  end

  context 'associations' do
    it 'has many responses' do
      expect(time_period1).to have_many(:responses).dependent(:destroy)
    end

    it 'has many emotions trough responses' do
      expect(time_period1).to have_many(:emotions)
    end

    it 'has many time_sheet_entries' do
      expect(time_period1).to have_many(:time_sheet_entries).dependent(:destroy)
    end
  end

  context 'Validations' do
    subject { FactoryBot.create(:time_period) }
    it { is_expected.to validate_presence_of(:start_date) }
    it { is_expected.to validate_presence_of(:end_date) }

    it 'fails when end_date earlier then start_date' do
      time_period1.end_date = time_period1.start_date - 1.day
      expect(time_period1).to_not be_valid
    end
  end

  describe 'model methods' do
    before(:each) do
      TimePeriod.destroy_all
      allow(ENV).to receive(:[]).with('START_WEEK_DAY').and_return('monday')
      allow(ENV).to receive(:[]).with('DAY_TO_SEND_INVITES').and_return('friday')
    end

    context '#create_time_period' do
      it 'uses a mocked environment variable' do
        start_week = ENV['START_WEEK_DAY']
        due_date_week = ENV['DAY_TO_SEND_INVITES']
        expect(start_week).to eq('monday')
        expect(due_date_week).to eq('friday')
      end
      it 'should create new time period record' do
        last_monday = Date.current.beginning_of_week(:monday)
        new_time_period = TimePeriod.create_time_period
        expect(new_time_period.start_date).to eq(last_monday)
        expect(new_time_period.end_date).to eq(last_monday + 6.days)
        expect(new_time_period.due_date).to eq(last_monday + 4.days)
      end
    end

    context '#current' do
      it 'return current time period' do
        current_time_period = FactoryBot.create(:time_period, start_date: Date.current, end_date: Date.current + 6.days)
        expect(TimePeriod.current).to eq(current_time_period)
      end
    end

    context '#date_range' do
      it 'returns the correct date range string' do
        start_date = time_period1.first_working_day.strftime(DateFormats::MONTH_DAY)
        end_date = time_period1.last_working_day.strftime(DateFormats::MONTH_DAY_YEAR_COMMA)

        expect(time_period1.date_range).to eq("#{start_date} - #{end_date}")
      end
    end

    context '#find_or_create_time_period' do
      subject { TimePeriod.find_or_create_time_period }

      it 'should create new time period' do
        expect { subject }.to change { TimePeriod.count }.by(1)
      end
      it 'should return current time period' do
        current_time_period = FactoryBot.create(:time_period, start_date: Date.current, end_date: Date.current + 6.days, due_date: Date.current + 4.days)
        expect(subject).to eq(current_time_period)
      end
    end
  end

  describe '.create_time_period with day names from ENV' do
    include ActiveSupport::Testing::TimeHelpers

    let(:wednesday) { Date.new(2026, 12, 23) }

    around { |example| travel_to(wednesday) { example.run } }

    before do
      TimePeriod.destroy_all
      stub_const('ENV', ENV.to_hash.merge('START_WEEK_DAY' => start_week_day, 'DAY_TO_SEND_INVITES' => day_to_send_invites))
    end

    let(:start_week_day) { 'monday' }
    let(:day_to_send_invites) { 'friday' }

    ['Friday', 'FRIDAY', ' friday '].each do |value|
      context "when DAY_TO_SEND_INVITES is #{value.inspect}" do
        let(:day_to_send_invites) { value }

        it 'sets due_date to the Friday of the period' do
          expect(TimePeriod.create_time_period.due_date).to eq(Date.new(2026, 12, 25))
        end
      end
    end

    ['Tuesday', 'TUESDAY', ' tuesday '].each do |value|
      context "when START_WEEK_DAY is #{value.inspect}" do
        let(:start_week_day) { value }

        it 'starts the period on Tuesday' do
          time_period = TimePeriod.create_time_period

          expect(time_period.start_date).to eq(Date.new(2026, 12, 22))
          expect(time_period.end_date).to eq(Date.new(2026, 12, 28))
          expect(time_period.due_date).to eq(Date.new(2026, 12, 25))
        end
      end
    end

    context 'when the day names are blank' do
      let(:start_week_day) { ' ' }
      let(:day_to_send_invites) { '' }

      it 'falls back to Monday and Friday' do
        time_period = TimePeriod.create_time_period

        expect(time_period.start_date).to eq(Date.new(2026, 12, 21))
        expect(time_period.due_date).to eq(Date.new(2026, 12, 25))
      end
    end
  end

  describe '.overdue_after_forced_date' do
    include ActiveSupport::Testing::TimeHelpers

    REFERENCE_DATE = Date.new(2026, 2, 17)

    around { |example| travel_to(REFERENCE_DATE) { example.run } }

    let!(:period1) do
      create(:time_period,
             start_date: REFERENCE_DATE - 30.days,
             end_date: REFERENCE_DATE - 25.days)
    end

    let!(:period2) do
      create(:time_period,
             start_date: REFERENCE_DATE - 20.days,
             end_date: REFERENCE_DATE - 15.days)
    end

    let!(:period3) do
      create(:time_period,
             start_date: REFERENCE_DATE - 5.days,
             end_date: REFERENCE_DATE - 1.day)
    end

    context 'when TIMESHEET_START_FORCED_ENTRY_DATE is in the past' do
      before do
        stub_const('ENV', ENV.to_hash.merge(
                            'TIMESHEET_START_FORCED_ENTRY_DATE' => (REFERENCE_DATE - 21.days).strftime(DateFormats::STANDARD_DATE)
        ))
      end

      it 'returns periods after forced date' do
        result = TimePeriod.overdue_after_forced_date
        expect(result).to contain_exactly(period2, period3)
      end
    end

    context 'when TIMESHEET_START_FORCED_ENTRY_DATE is today' do
      before do
        stub_const('ENV', ENV.to_hash.merge(
                            'TIMESHEET_START_FORCED_ENTRY_DATE' => REFERENCE_DATE.strftime(DateFormats::STANDARD_DATE)
        ))
      end

      it 'returns periods with end_date today or later (empty if none)' do
        expect(TimePeriod.overdue_after_forced_date).to be_empty
      end
    end

    context 'when TIMESHEET_START_FORCED_ENTRY_DATE is in the future' do
      before do
        stub_const('ENV', ENV.to_hash.merge(
                            'TIMESHEET_START_FORCED_ENTRY_DATE' => (REFERENCE_DATE + 5.days).strftime(DateFormats::STANDARD_DATE)
        ))
      end

      it 'returns empty set' do
        expect(TimePeriod.overdue_after_forced_date).to be_empty
      end
    end

    context 'when TIMESHEET_START_FORCED_ENTRY_DATE is not set' do
      before do
        stub_const('ENV', ENV.to_hash.except('TIMESHEET_START_FORCED_ENTRY_DATE'))
      end

      it 'returns empty set' do
        expect(TimePeriod.overdue_after_forced_date).to be_empty
      end
    end
  end
end
