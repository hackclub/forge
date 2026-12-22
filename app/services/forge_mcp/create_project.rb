module ForgeMcp
  class CreateProject < BaseTool
    description "Create a draft project owned by you."
    annotations(destructive_hint: false, open_world_hint: false)
    input_schema(
      properties: {
        name: { type: "string" },
        subtitle: { type: "string" },
        repo_link: { type: "string", description: "Full http(s) URL" },
        tier: { type: "string", enum: Project::TIERS.drop(1) },
        tags: { type: "array", items: { type: "string" } },
        uses_ai: { type: "boolean" },
        ai_usage: { type: "string", description: "How AI was used" }
      },
      required: [ "name", "tier" ],
      additionalProperties: false
    )

    def perform(**attributes)
      raise Error, Project::CREATION_CLOSED_MESSAGE if Project.creation_closed?

      project = Project.new(**attributes, user: user, status: :draft)
      authorize project, :create?
      project.save!
      audit!("project.created", target: project, label: project.name, metadata: { tier: project.tier, build_review: project.build_review })

      serialize_project(project)
    end
  end
end
