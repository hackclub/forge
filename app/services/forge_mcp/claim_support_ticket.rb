module ForgeMcp
  class ClaimSupportTicket < BaseTool
    description "Claim an open support ticket as yourself. Updates the ticket in the staff Slack channel."
    annotations(destructive_hint: false, open_world_hint: true)
    input_schema(
      properties: { ticket_id: { type: "integer" } },
      required: [ "ticket_id" ],
      additionalProperties: false
    )

    def self.available_to?(user)
      user.has_permission?("support")
    end

    def perform(ticket_id:)
      ticket = SupportTicket.find(ticket_id)
      authorize ticket, :claim?
      ticket.with_lock do
        raise Error, "This ticket is already #{ticket.status}." unless ticket.open?

        ticket.claim!(user)
      end
      SupportTicketJob.update_bts_message(ticket)
      audit!("support_ticket.claimed", target: ticket, label: ticket.slack_display_name)

      serialize_ticket(ticket)
    end
  end
end
