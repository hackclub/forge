module ForgeMcp
  class UpdateDevlog < BaseTool
    description "Edit a devlog entry. Only the fields you pass are changed."
    annotations(idempotent_hint: true, open_world_hint: false)
    input_schema(
      properties: {
        devlog_id: { type: "integer" },
        title: { type: "string" },
        content: { type: "string", description: "Markdown, replaces the existing content" },
        time_spent: { type: "string", description: "For example \"2.5 hours\" or \"1h 30m\". Ask the user, never estimate it." }
      },
      required: [ "devlog_id" ],
      additionalProperties: false
    )

    def perform(devlog_id:, **attributes)
      devlog = Devlog.find(devlog_id)
      authorize devlog, :update?
      project = devlog.project
      raise Error, "This project's devlogs sync from JOURNAL.md, so edit them there." if project.devlog_mode == "git"
      raise Error, "Pass at least one field to change." if attributes.empty?

      if attributes.key?(:time_spent)
        attributes[:time_spent] = TimeSpentParser.normalize(attributes[:time_spent])
        attributes[:time_hours] = TimeSpentParser.parse(attributes[:time_spent])
      end
      devlog.assign_attributes(attributes)
      requirement_errors = devlog.submission_requirement_errors
      raise Error, "Please fix these issues: #{requirement_errors.join(', ')}" if requirement_errors.any?

      devlog.save!
      audit!("devlog.updated", target: devlog, label: devlog.title, metadata: { project_id: project.id, airtable_sent: project.airtable_sent?, changes: changes_for(devlog) })

      serialize_devlog(devlog)
    end
  end
end
