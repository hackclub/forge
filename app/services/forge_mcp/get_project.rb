module ForgeMcp
  class GetProject < BaseTool
    description "Get one project with its devlog list. Includes review feedback, and staff notes and review history if you have the projects permission. Use get_devlog for devlog text."
    annotations(read_only_hint: true, destructive_hint: false, open_world_hint: false)
    input_schema(
      properties: { project_id: { type: "integer" } },
      required: [ "project_id" ],
      additionalProperties: false
    )

    def perform(project_id:)
      project = Project.find(project_id)
      authorize project, :show?
      devlogs = project.devlogs.includes(:user).to_a

      data = serialize_project(project).merge(
        description: project.description,
        pitch_text: project.pitch_text,
        devlog_mode: project.devlog_mode,
        uses_ai: project.uses_ai,
        ai_usage: project.ai_usage,
        total_hours: (project.override_hours || devlogs.sum(&:parsed_hours)).to_f.round(2),
        devlogs: devlogs.map { |devlog| serialize_devlog(devlog) }
      )
      data[:review_feedback] = project.review_feedback if projects_permission? || project.member?(user)
      data.merge!(staff_details(project)) if projects_permission?
      data
    end

    private

    def projects_permission?
      user.has_permission?("projects")
    end

    def staff_details(project)
      {
        notes: project.project_notes.includes(:author).order(created_at: :desc).map { |note|
          { id: note.id, content: note.content, author: serialize_user(note.author), created_at: note.created_at.iso8601 }
        },
        review_history: project.admin_review_history.map { |event|
          { action: event.action, actor: event.actor&.display_name, feedback: event.metadata["feedback"], created_at: event.created_at.iso8601 }
        }
      }
    end
  end
end
