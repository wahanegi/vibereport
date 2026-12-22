class RemindCheckInEmailWorker
  attr_reader :users

  def initialize
    @users = User.opt_in
  end

  def run_notification
    return unless Date.current.strftime(DateFormats::DAY_NAME_FULL).casecmp?(ENV['DAY_TO_SEND_FINAL_REMINDER'] || '')

    if time_period.nil?
      Rails.logger.warn('RemindCheckInEmailWorker: no current time period, reminders were not sent')
      return
    end

    send_reminder_emails!
  end

  def time_period
    @time_period ||= TimePeriod.find_or_create_time_period
  end

  private

  def send_reminder_emails!
    users.each do |user|
      next if user_has_current_response?(user)

      send_reminder_email(user, time_period)
    end
  end

  def send_reminder_email(user, time_period)
    UserEmailMailer.auto_remind_checkin(user, time_period).deliver_now
  end

  def user_has_current_response?(user)
    user.responses.exists?(time_period_id: time_period.id)
  end
end
