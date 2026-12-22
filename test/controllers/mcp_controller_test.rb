require "test_helper"

class McpControllerTest < ActionDispatch::IntegrationTest
  setup { host! "localhost" }

  def make_user(attrs = {})
    token = SecureRandom.hex(6)
    User.create!({
      avatar: "avatar",
      display_name: "User #{token}",
      email: "#{token}@example.com",
      timezone: "UTC",
      slack_id: "S#{token}",
      hca_id: "H#{token}",
      roles: [ "user" ],
      nda_bypass: true,
      onboarded_at: Time.current
    }.merge(attrs))
  end

  def make_staff(role = "admin", **attrs)
    make_user(roles: [ "user", role ], permissions: User::ROLE_DEFAULT_PERMISSIONS.fetch(role), **attrs)
  end

  def rpc(user, method, params = {}, token: user.mcp_tokens.create!(name: "test").plaintext)
    post mcp_path,
      params: { jsonrpc: "2.0", id: 1, method: method, params: params }.to_json,
      headers: {
        "Authorization" => "Bearer #{token}",
        "Content-Type" => "application/json",
        "Accept" => "application/json, text/event-stream",
        "MCP-Protocol-Version" => "2025-06-18"
      }
    response.parsed_body
  end

  def call_tool(user, name, arguments = {})
    result = rpc(user, "tools/call", { name: name, arguments: arguments }).fetch("result")
    text = result.dig("content", 0, "text")
    result["isError"] ? { "error" => text } : JSON.parse(text)
  end

  def with_nda_status(status)
    original = NdaService.method(:status)
    NdaService.define_singleton_method(:status) { |*_| { status: status } }
    yield
  ensure
    NdaService.define_singleton_method(:status, original)
  end

  def sign_in_as(user)
    original = User.method(:exchange_hca_token)
    User.define_singleton_method(:exchange_hca_token) { |*_| user }
    get hca_callback_path, params: { code: "x" }
  ensure
    User.define_singleton_method(:exchange_hca_token, original)
  end

  test "staff create working tokens and can't revoke someone else's" do
    staff = make_staff
    other = make_staff.mcp_tokens.create!(name: "other")
    sign_in_as(staff)

    post mcp_tokens_path, params: { name: "Laptop" }
    plaintext = flash[:mcp_token]
    assert_not_equal plaintext, staff.mcp_tokens.sole.token_digest
    rpc(staff, "tools/list", token: plaintext)
    assert_response :success

    delete mcp_token_path(other)
    assert McpToken.exists?(other.id)
    delete mcp_token_path(staff.mcp_tokens.sole)
    assert_empty staff.mcp_tokens.reload
  end

  test "builders and impersonators can't create tokens" do
    builder = make_user
    sign_in_as(builder)
    assert_no_difference("McpToken.count") { post mcp_tokens_path, params: { name: "Laptop" } }

    superadmin = make_staff
    superadmin.update!(permissions: superadmin.permissions + [ "superadmin" ])
    sign_in_as(superadmin)
    post impersonate_path(user_id: make_staff.id)
    assert_no_difference("McpToken.count") { post mcp_tokens_path, params: { name: "Laptop" } }
  end

  test "rejects missing, unknown and revoked tokens" do
    staff = make_staff
    token = staff.mcp_tokens.create!(name: "test")

    post mcp_path
    assert_response :unauthorized
    rpc(staff, "tools/list", token: "forge_mcp_nope")
    assert_response :unauthorized

    token.destroy!
    rpc(staff, "tools/list", token: token.plaintext)
    assert_response :unauthorized
  end

  test "rejects builders, banned staff and staff without an NDA" do
    rpc(make_user, "tools/list")
    assert_response :forbidden
    rpc(make_staff(is_banned: true), "tools/list")
    assert_response :forbidden
    with_nda_status("unsigned") { rpc(make_staff(nda_bypass: false), "tools/list") }
    assert_response :forbidden
    with_nda_status("signed") { rpc(make_staff(nda_bypass: false), "tools/list") }
    assert_response :success
  end

  test "initializes and lists only permitted tools" do
    assert_equal "forge", rpc(make_staff, "initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "t", version: "1" } }).dig("result", "serverInfo", "name")

    names = rpc(make_staff("reviewer"), "tools/list").dig("result", "tools").pluck("name")
    assert_includes names, "add_project_note"
    assert_not_includes names, "claim_support_ticket"
    assert_match "Tool not found", rpc(make_staff("reviewer"), "tools/call", { name: "claim_support_ticket", arguments: { ticket_id: 1 } }).to_json
  end

  test "creates, reads and updates a project with an audit trail" do
    staff = make_staff
    project = call_tool(staff, "create_project", { name: "Robot", tier: "tier_3" })

    assert_equal "draft", project["status"]
    assert_equal "Robot 2", call_tool(staff, "update_project", { project_id: project["id"], name: "Robot 2" })["name"]
    assert_equal "Robot 2", call_tool(staff, "get_project", { project_id: project["id"] })["name"]
    assert_equal [ project["id"] ], call_tool(staff, "list_projects", { mine: true })["projects"].pluck("id")

    event = AuditEvent.find_by!(action: "project.updated", target_id: project["id"])
    assert_equal staff, event.actor
    assert_equal "mcp", event.metadata["via"]
    assert_equal staff.id.to_s, Project.find(project["id"]).versions.last.whodunnit
  end

  test "status and tier can't be changed" do
    staff = make_staff
    project = staff.projects.create!(name: "Robot", tier: "tier_3")

    assert call_tool(staff, "update_project", { project_id: project.id, status: "approved" })["error"]
    assert call_tool(staff, "update_project", { project_id: project.id, tier: "tier_1" })["error"]
    assert_equal [ "draft", "tier_3" ], project.reload.values_at(:status, :tier)
  end

  test "policies apply to other people's projects" do
    project = make_user.projects.create!(name: "Robot", tier: "tier_3")

    assert call_tool(make_staff("reviewer"), "update_project", { project_id: project.id, name: "Nope" })["error"]
    assert_match "own or collaborate", call_tool(make_staff, "create_devlog", { project_id: project.id, title: "A", content: "B", time_spent: "1h" })["error"]
    assert_equal "Robot", project.reload.name
    assert_empty project.devlogs
  end

  test "reviewers add notes and support claims tickets once" do
    project = make_user.projects.create!(name: "Robot", tier: "tier_3")
    assert_equal "Looks good", call_tool(make_staff("reviewer"), "add_project_note", { project_id: project.id, content: "Looks good" })["content"]

    ticket = SupportTicket.create!(slack_user_id: "U1", channel_id: "C1", thread_ts: SecureRandom.hex, bts_channel_id: "C2", original_text: "Help")
    support = make_staff("support")
    assert_includes call_tool(support, "list_support_tickets")["tickets"].pluck("id"), ticket.id
    assert_equal "claimed", call_tool(support, "claim_support_ticket", { ticket_id: ticket.id })["status"]
    assert_match "already claimed", call_tool(make_staff("support"), "claim_support_ticket", { ticket_id: ticket.id })["error"]
  end
end
