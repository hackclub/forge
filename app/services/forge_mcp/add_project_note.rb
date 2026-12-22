module ForgeMcp
  class AddProjectNote < BaseTool
    description "Add an internal staff note to a project. Builders can't see it."
    annotations(destructive_hint: false, open_world_hint: false)
    input_schema(
      properties: {
        project_id: { type: "integer" },
        content: { type: "string" }
      },
      required: [ "project_id", "content" ],
      additionalProperties: false
    )

    def self.available_to?(user)
      user.has_permission?("projects")
    end

    def perform(project_id:, content:)
      project = Project.find(project_id)
      authorize project, :review?

      note = project.project_notes.create!(content: content, author: user)
      audit!("project.note_added", target: project, label: project.name, metadata: { note_id: note.id, content: note.content })

      { id: note.id, project_id: project.id, content: note.content }
    end
  end
end
