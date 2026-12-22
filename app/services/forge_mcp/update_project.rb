module ForgeMcp
  class UpdateProject < BaseTool
    description "Edit a project's details. Only the fields you pass are changed. Status and tier can't be changed here."
    annotations(idempotent_hint: true, open_world_hint: false)
    input_schema(
      properties: {
        project_id: { type: "integer" },
        name: { type: "string" },
        subtitle: { type: "string" },
        repo_link: { type: "string", description: "Full http(s) URL" },
        tags: { type: "array", items: { type: "string" }, description: "Replaces all existing tags" },
        uses_ai: { type: "boolean" },
        ai_usage: { type: "string", description: "How AI was used" }
      },
      required: [ "project_id" ],
      additionalProperties: false
    )

    def perform(project_id:, **attributes)
      project = Project.find(project_id)
      authorize project, :update?
      raise Error, "Pass at least one field to change." if attributes.empty?

      project.update!(attributes)
      audit!("project.updated", target: project, label: project.name, metadata: { changed: attributes.keys, changes: changes_for(project) })

      serialize_project(project)
    end
  end
end
