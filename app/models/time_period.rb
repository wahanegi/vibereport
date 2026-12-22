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
class TimePeriod < ApplicationRecord
  has_one :fun_question, dependent: :destroy
  has_one :innovation_topic, dependent: :nullify
  has_many :responses, dependent: :destroy
  has_many :emotions, through: :responses
  has_many :shoutouts, dependent: :destroy
  has_many :time_sheet_entries, dependent: :destroy

  before_create :slugify

  validates :end_date, :start_date, presence: true
  validates :end_date, comparison: { greater_than: :start_date }

  scope :ordered, -> { order(start_date: :desc) }
  scope :with_responses_by_team, ->(team) { joins(responses: { user: :user_teams }).where(user_teams: { team_id: team.id }) }
  scope :finished, -> { where(end_date: ..Date.yesterday) }

  def slugify
    self.slug = SecureRandom.hex(5)
  end

  class << self
    def current_time_period
      TimePeriod.find_by(start_date: Date.current.., end_date: ..Date.current + 6.days)
    end

    def current
      TimePeriod.find_by(start_date: ..Date.current, end_date: Date.current..)
    end

    def find_or_create_time_period
      TimePeriod.current || TimePeriod.create_time_period
    end

    def previous_time_period
      find_or_create_time_period
      TimePeriod.find_by(end_date: TimePeriod.current.end_date.ago(1.week))
    end

    def create_time_period
      return if current_time_period.present?

      start_date = Date.current.beginning_of_week(day_that_week_starts)
      end_date = start_date + 6.days
      due_date = (start_date..end_date).find { |date| date.strftime(DateFormats::DAY_NAME_FULL).downcase.to_sym == day_to_send_invites }
      TimePeriod.create!(start_date:, end_date:, due_date:)
    end

    def day_that_week_starts
      day_name_from_env('START_WEEK_DAY') || :monday
    end

    def day_to_send_invites
      day_name_from_env('DAY_TO_SEND_INVITES') || :friday
    end

    private

    def day_name_from_env(key)
      ENV[key].to_s.strip.downcase.presence&.to_sym
    end
  end

  def first_working_day
    start_date.beginning_of_week
  end

  def last_working_day
    start_date.end_of_week(:saturday)
  end

  def date_range(start_format = DateFormats::MONTH_DAY,
                 end_format = DateFormats::MONTH_DAY_YEAR_COMMA)
    "#{first_working_day.strftime(start_format)} - #{last_working_day.strftime(end_format)}"
  end

  def date_range_for_csv
    "#{first_working_day.strftime(DateFormats::MONTH_DAY)} - #{last_working_day.strftime(DateFormats::MONTH_DAY_YEAR)}"
  end

  def self.overdue_after_forced_date
    forced_entry_date = ENV.fetch('TIMESHEET_START_FORCED_ENTRY_DATE', nil)
    return none if forced_entry_date.blank?

    start_date = Date.strptime(forced_entry_date, DateFormats::STANDARD_DATE)
    where(end_date: start_date...Date.current)
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[time_sheet_entries]
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[due_date end_date slug start_date]
  end
end
