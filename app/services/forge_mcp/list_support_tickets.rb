module ForgeMcp
  class ListSupportTickets < BaseTool
    LIMIT = 50

    description "List or search support tickets, oldest first, up to 50. Defaults to open tickets."
    annotations(read_only_hint: true, destructive_hint: false, open_world_hint: false)
    input_schema(
      properties: {
        status: { type: "string", enum: SupportTicket.statuses.keys },
        query: { type: "string", description: "Search by name or question text" }
      },
      additionalProperties: false
    )

    def self.available_to?(user)
      user.has_permission?("support")
    end

    def perform(status: "open", query: nil)
      authorize SupportTicket, :index?
      tickets = Pundit.policy_scope!(user, SupportTicket).where(status: status).search(query).order(created_at: :asc).limit(LIMIT)

      { tickets: tickets.map { |ticket| serialize_ticket(ticket) } }
    end
  end
end
