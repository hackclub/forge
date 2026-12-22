module ForgeMcp
  class CreateDevlog < BaseTool
    description "Add a devlog entry, authored by you, to a project you own or collaborate on."
    annotations(destructive_hint: false, open_world_hint: false)
    input_schema(
      properties: {
        project_id: { type: "integer" },
        title: { type: "string" },
        content: { type: "string", description: "Markdown" },
        time_spent: { type: "string", description: "For example \"2.5 hours\" or \"1h 30m\". Ask the user, never estimate it." }
      },
      required: [ "project_id", "title", "content", "time_spent" ],
      additionalProperties: false
    )

    def perform(project_id:, title:, content:, time_spent:)
      project = Project.find(project_id)
      authorize project, :create_devlog?
      raise Error, "You can only add devlogs to projects you own or collaborate on." unless project.member?(user)
      raise Error, "This project's devlogs sync from JOURNAL.md, so edit them there." if project.devlog_mode == "git"

      time_spent = TimeSpentParser.normalize(time_spent)
      devlog = project.devlogs.build(title: title, content: content, time_spent: time_spent, time_hours: TimeSpentParser.parse(time_spent), user: user)
      requirement_errors = devlog.submission_requirement_errors
      raise Error, "Please fix these issues: #{requirement_errors.join(', ')}" if requirement_errors.any?

      devlog.save!
      user.record_activity!
      audit!("devlog.created", target: devlog, label: devlog.title, metadata: { project_id: project.id, title: devlog.title, time_spent: devlog.time_spent })

      serialize_devlog(devlog)
    end
  end
end
