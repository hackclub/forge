class CloseStaleSupportTicketJob < ApplicationJob
  MESSAGE = "This ticket has gone stale! We're closing it now - feel free to make a new one if still needed!".freeze
  INTERVAL = 2.seconds

  queue_as :default

  retry_on Slack::Web::Api::Errors::TooManyRequestsError, wait: 1.minute, attempts: 5
  discard_on ActiveJob::DeserializationError

  def self.enqueue_all(tickets, user)
    jobs = tickets.each_with_index.map { |ticket, index| new(ticket, user).set(wait: index * INTERVAL) }
    ActiveJob.perform_all_later(jobs)
  end

  def perform(ticket, user)
    closed = ticket.with_lock do
      next false if ticket.resolved?

      post_message(ticket, user)
      ticket.update!(
        status: :resolved,
        resolved_by_slack_id: user.slack_id,
        resolved_by_name: user.display_name,
        resolved_at: Time.current
      )
    end
    return unless closed

    add_resolved_reaction(ticket)
    SupportTicketJob.delete_bts_message(ticket)
    SupportTicketJob.update_public_response(ticket)
  end

  private

  def post_message(ticket, user)
    slack_client.chat_postMessage(
      channel: ticket.channel_id,
      thread_ts: ticket.thread_ts,
      text: MESSAGE,
      username: user.display_name,
      icon_url: user.avatar,
      metadata: {
        event_type: "forge_message",
        event_payload: { source_user_id: user.slack_id }
      }
    )
  end

  def add_resolved_reaction(ticket)
    slack_client.reactions_add(channel: ticket.channel_id, timestamp: ticket.thread_ts, name: "white_check_mark")
  rescue StandardError => e
    Rails.logger.error("Failed to add resolved reaction: #{e.message}")
  end

  def slack_client
    @slack_client ||= Slack::Web::Client.new(token: ENV.fetch("SLACK_BOT_TOKEN", nil))
  end
end
