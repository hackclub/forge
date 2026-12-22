module ForgeMcp
  class ListProjects < BaseTool
    PER_PAGE = 25

    description "List or search Forge projects, newest first, 25 per page."
    annotations(read_only_hint: true, destructive_hint: false, open_world_hint: false)
    input_schema(
      properties: {
        query: { type: "string", description: "Search by name or description" },
        status: { type: "string", enum: Project.statuses.keys },
        tier: { type: "string", enum: Project::ALL_TIERS },
        mine: { type: "boolean", description: "Only projects you own or collaborate on" },
        page: { type: "integer", minimum: 1 }
      },
      additionalProperties: false
    )

    def perform(query: nil, status: nil, tier: nil, mine: false, page: 1)
      scope = mine ? member_projects : visible_projects
      scope = scope.where(status: status) if status
      scope = scope.where(tier: tier) if tier
      scope = scope.search(query) if query.present?
      projects = scope.includes(:user).order(created_at: :desc).offset((page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a

      {
        projects: projects.first(PER_PAGE).map { |project| serialize_project(project) },
        next_page: projects.size > PER_PAGE ? page + 1 : nil
      }
    end

    private

    def kept_projects
      Pundit.policy_scope!(user, Project).kept
    end

    def member_projects
      kept_projects.where(user_id: user.id).or(kept_projects.where(id: user.project_collaborations.select(:project_id)))
    end

    def visible_projects
      return kept_projects if user.has_permission?("projects")

      kept_projects.where(hidden: false).or(member_projects)
    end
  end
end
