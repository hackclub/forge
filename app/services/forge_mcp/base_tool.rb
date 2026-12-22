module ForgeMcp
  class BaseTool < MCP::Tool
    APP_URL = ENV.fetch("APP_URL", "https://forge.hackclub.com").chomp("/").freeze

    class Error < StandardError; end

    class << self
      def available_to?(_user)
        true
      end

      def call(server_context:, **arguments)
        result = new(server_context).perform(**arguments)
        MCP::Tool::Response.new([ { type: "text", text: result.to_json } ])
      rescue ActiveRecord::RecordNotFound, Pundit::NotAuthorizedError
        error_response("Not found, or you don't have permission to do that.")
      rescue ActiveRecord::RecordInvalid => e
        error_response(e.record.errors.full_messages.join(", "))
      rescue Error => e
        error_response(e.message)
      end

      private

      def error_response(message)
        MCP::Tool::Response.new([ { type: "text", text: message } ], error: true)
      end
    end

    def initialize(server_context)
      @user = server_context[:user]
      @ip_address = server_context[:ip_address]
    end

    private

    attr_reader :user

    def authorize(record, query)
      Pundit.authorize(user, record, query)
    end

    def audit!(action, target:, label:, metadata: {})
      AuditEvent.create!(
        actor: user,
        action: action,
        target: target,
        target_label: label,
        metadata: metadata.merge(via: "mcp"),
        ip_address: @ip_address
      )
    end

    def changes_for(record)
      record.saved_changes.except("updated_at").transform_values { |(from, to)| { from: from, to: to } }
    end

    def serialize_user(person)
      { id: person.id, display_name: person.display_name }
    end

    def serialize_project(project)
      {
        id: project.id,
        name: project.name,
        subtitle: project.subtitle,
        status: project.status,
        tier: project.tier,
        tags: project.tags,
        repo_link: project.repo_link,
        owner: serialize_user(project.user),
        created_at: project.created_at.iso8601,
        url: "#{APP_URL}/projects/#{project.id}"
      }
    end

    def serialize_devlog(devlog)
      {
        id: devlog.id,
        project_id: devlog.project_id,
        title: devlog.title,
        time_spent: devlog.time_spent,
        hours: devlog.parsed_hours.to_f,
        author: serialize_user(devlog.user),
        created_at: devlog.created_at.iso8601
      }
    end

    def serialize_ticket(ticket)
      {
        id: ticket.id,
        from: ticket.slack_display_name,
        text: ticket.original_text,
        status: ticket.status,
        claimed_by: ticket.claimed_by_name,
        slack_thread_url: ticket.slack_thread_url,
        created_at: ticket.created_at.iso8601
      }
    end
  end
end
