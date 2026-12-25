# frozen_string_literal: true

module PasswordReminders
  # Fills reminder fields the client omitted (missing or blank) from the user's
  # preferences.reminder_defaults. Values the client sends are kept as-is and
  # validated by the model.
  class Defaults
    FALLBACK = { 'lead_days' => 7, 'repeat' => 'none' }.freeze

    def self.apply(user, attrs)
      new(user).apply(attrs)
    end

    def initialize(user)
      @user = user
    end

    # Returns { reminder_date:, repeat: }
    def apply(attrs)
      attrs = attrs.to_h.stringify_keys

      {
        reminder_date: attrs['reminder_date'].presence || default_reminder_date,
        repeat: attrs['repeat'].presence || defaults['repeat']
      }
    end

    # Today in the user's time zone plus lead_days, but never earlier than
    # tomorrow on the server's calendar: reminder_date must be in the future,
    # so lead_days 0 (or a user time zone behind the server's) becomes tomorrow.
    def default_reminder_date
      [user_today + defaults['lead_days'].to_i, Date.current + 1].max
    end

    private

    attr_reader :user

    def defaults
      @defaults ||= FALLBACK.merge(preferences&.reminder_defaults.to_h.stringify_keys.compact)
    end

    def user_today
      Time.current.in_time_zone(user_time_zone).to_date
    end

    def user_time_zone
      ActiveSupport::TimeZone[preferences&.timezone.to_s] || Time.zone
    end

    def preferences
      user.user_preference
    end
  end
end
