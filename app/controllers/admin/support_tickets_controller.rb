require "csv"

class Admin::SupportTicketsController < Admin::ApplicationController
  EXPORT_COLUMNS = %w[
    id status slack_display_name slack_user_id original_text claimed_by_name claimed_at
    resolved_by_name resolved_at created_at slack_thread_url bts_thread_url
  ].freeze

  before_action :require_support_permission!
  before_action :set_ticket, only: [ :show, :reply, :claim, :resolve, :destroy ]

  def index
    authorize SupportTicket

    render_support ticket: nil, messages: [], can: nil, leaderboard: -> { build_leaderboard }
  end

  def export
    authorize SupportTicket

    count = 0
    csv = CSV.generate do |out|
      out << EXPORT_COLUMNS
      policy_scope(SupportTicket).find_each(order: :desc) do |ticket|
        out << EXPORT_COLUMNS.map { |column| csv_value(ticket.public_send(column)) }
        count += 1
      end
    end

    audit!("support_ticket.exported", metadata: { count: count })
    send_data csv, filename: "forge-support-tickets-#{Date.current}.csv", type: "text/csv"
  end

  def close_stale
    authorize SupportTicket

    tickets = policy_scope(SupportTicket).stale.order(:created_at).to_a
    return redirect_to admin_support_tickets_path(filter_params), notice: "No stale tickets to close." if tickets.empty?

    CloseStaleSupportTicketJob.enqueue_all(tickets, current_user)
    audit!("support_ticket.stale_closed", metadata: { count: tickets.size, ticket_ids: tickets.map(&:id) })
    redirect_to admin_support_tickets_path(filter_params), notice: "Closing #{helpers.pluralize(tickets.size, "stale ticket")} in the background."
  end

  def show
    authorize @ticket

    render_support(
      ticket: serialize_ticket_detail(@ticket),
      messages: -> { fetch_thread_messages(@ticket) },
      can: {
        reply: policy(@ticket).reply?,
        claim: policy(@ticket).claim?,
        resolve: policy(@ticket).resolve?,
        destroy: policy(@ticket).destroy?
      }
    )
  end

  def reply
    authorize @ticket
    text = params[:message].to_s.strip
    return redirect_to admin_support_ticket_path(@ticket, filter_params), alert: "Message cannot be blank." if text.blank?

    slack_client.chat_postMessage(
      channel: @ticket.channel_id,
      thread_ts: @ticket.thread_ts,
      text: text,
      username: current_user.display_name,
      icon_url: current_user.avatar,
      metadata: {
        event_type: "forge_message",
        event_payload: { source_user_id: current_user.slack_id }
      }
    )

    audit!("support_ticket.replied", target: @ticket, label: @ticket.slack_display_name, metadata: { message: text })
    redirect_to admin_support_ticket_path(@ticket, filter_params), notice: "Reply sent."
  rescue StandardError => e
    Rails.logger.error("Support reply failed: #{e.message}")
    redirect_to admin_support_ticket_path(@ticket, filter_params), alert: "Failed to send reply."
  end

  def claim
    authorize @ticket
    return redirect_to admin_support_ticket_path(@ticket, filter_params) if @ticket.resolved?

    @ticket.claim!(current_user)
    SupportTicketJob.update_bts_message(@ticket)
    audit!("support_ticket.claimed", target: @ticket, label: @ticket.slack_display_name)
    redirect_to admin_support_ticket_path(@ticket, filter_params), notice: "Ticket claimed."
  end

  def resolve
    authorize @ticket
    return redirect_to admin_support_ticket_path(@ticket, filter_params), notice: "Already resolved." if @ticket.resolved?

    @ticket.update!(
      status: :resolved,
      resolved_by_slack_id: current_user.slack_id,
      resolved_by_name: current_user.display_name,
      resolved_at: Time.current
    )

    slack_client.chat_postMessage(
      channel: @ticket.channel_id,
      thread_ts: @ticket.thread_ts,
      text: "Ohohoho looks like this message has been marked resolved by <@#{current_user.slack_id}>, if you have any more questions feel free to make a new ticket"
    )
    slack_client.reactions_add(
      channel: @ticket.channel_id,
      timestamp: @ticket.thread_ts,
      name: "white_check_mark"
    )
    SupportTicketJob.delete_bts_message(@ticket)
    SupportTicketJob.update_public_response(@ticket)
    audit!("support_ticket.resolved", target: @ticket, label: @ticket.slack_display_name)
    redirect_to admin_support_ticket_path(@ticket, filter_params), notice: "Ticket resolved."
  rescue StandardError => e
    Rails.logger.error("Support resolve failed: #{e.message}")
    redirect_to admin_support_ticket_path(@ticket, filter_params), alert: "Failed to resolve ticket."
  end

  def destroy
    authorize @ticket
    audit!("support_ticket.destroyed", target: @ticket, label: @ticket.slack_display_name, metadata: { ticket_id: @ticket.id })
    @ticket.destroy
    redirect_to admin_support_tickets_path(filter_params), notice: "Ticket permanently deleted."
  end

  private

  def render_support(**props)
    scope = policy_scope(SupportTicket).search(filter_params[:query])
    scope = scope.where(status: current_filters[:status]) unless current_filters[:status] == "all"
    scope = current_filters[:sort] == "newest" ? scope.recent : scope.order(created_at: :asc)
    pagy, tickets = pagy(scope)

    render inertia: "Admin/SupportTickets/Index", props: {
      tickets: InertiaRails.scroll(pagy) { tickets.map { |t| serialize_ticket(t) } },
      filters: current_filters,
      counts: -> { SupportTicket.group(:status).count.transform_keys(&:to_s).merge("all" => SupportTicket.count) },
      stale_count: -> { policy(SupportTicket).close_stale? ? policy_scope(SupportTicket).stale.count : 0 },
      **props
    }
  end

  def csv_value(value)
    case value
    when Time then value.iso8601
    when String then value.sub(/\A(?=\s*[=+\-@])/, "'")
    else value
    end
  end

  def current_filters
    { status: "open", query: "", sort: "oldest" }.merge(filter_params)
  end

  def filter_params
    @filter_params ||= {
      status: params[:status].presence_in([ "all", *SupportTicket.statuses.keys ]),
      query: params[:query].to_s.strip.presence,
      sort: params[:sort].presence_in(%w[newest oldest])
    }.compact
  end

  def set_ticket
    @ticket = SupportTicket.find(params[:id])
  end

  def require_support_permission!
    require_permission!("support")
  end

  def fetch_thread_messages(ticket)
    result = slack_client.conversations_replies(
      channel: ticket.channel_id,
      ts: ticket.thread_ts,
      limit: 100
    )

    return [] unless result["ok"]

    result["messages"].map do |msg|
      user_info = fetch_slack_profile(msg["user"])
      {
        text: msg["text"],
        user: msg["user"],
        display_name: user_info[:display_name],
        avatar_url: user_info[:avatar_url],
        ts: msg["ts"],
        is_bot: msg["bot_id"].present?,
        created_at: Time.at(msg["ts"].to_f).strftime("%b %d, %Y %H:%M")
      }
    end
  rescue StandardError => e
    Rails.logger.error("Failed to fetch thread messages: #{e.message}")
    []
  end

  def fetch_slack_profile(slack_user_id)
    return { display_name: "Bot", avatar_url: nil } if slack_user_id.blank?

    result = slack_client.users_info(user: slack_user_id)
    profile = result&.user&.profile
    {
      display_name: profile&.display_name.presence || profile&.real_name.presence || "Unknown",
      avatar_url: profile&.image_72.presence
    }
  rescue StandardError
    { display_name: "Unknown", avatar_url: nil }
  end

  def slack_client
    @slack_client ||= Slack::Web::Client.new(token: ENV.fetch("SLACK_BOT_TOKEN", nil))
  end

  def serialize_ticket(ticket)
    {
      id: ticket.id,
      slack_display_name: ticket.slack_display_name,
      slack_avatar_url: ticket.slack_avatar_url,
      original_text: ticket.original_text.truncate(200),
      status: ticket.status,
      claimed_by_name: ticket.claimed_by_name,
      resolved_by_name: ticket.resolved_by_name,
      slack_thread_url: ticket.slack_thread_url,
      bts_thread_url: ticket.bts_thread_url,
      created_at: ticket.created_at.strftime("%b %d, %Y"),
      resolved_at: ticket.resolved_at&.strftime("%b %d, %Y %H:%M")
    }
  end

  def serialize_ticket_detail(ticket)
    {
      id: ticket.id,
      slack_display_name: ticket.slack_display_name,
      slack_avatar_url: ticket.slack_avatar_url,
      original_text: ticket.original_text,
      status: ticket.status,
      claimed_by_name: ticket.claimed_by_name,
      resolved_by_name: ticket.resolved_by_name,
      slack_thread_url: ticket.slack_thread_url,
      bts_thread_url: ticket.bts_thread_url,
      created_at: ticket.created_at.strftime("%b %d, %Y %H:%M"),
      resolved_at: ticket.resolved_at&.strftime("%b %d, %Y %H:%M")
    }
  end

  def build_leaderboard
    SupportTicket.resolved
      .where.not(resolved_by_name: nil)
      .group(:resolved_by_name)
      .order(Arel.sql("count(*) DESC"))
      .limit(10)
      .count
      .map { |name, count| { name: name, count: count } }
  end
end
