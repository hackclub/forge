class McpController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods
  include NdaGate

  before_action :authenticate_token!
  before_action :require_staff!
  before_action :set_paper_trail_whodunnit

  def handle
    status, headers, body = ForgeMcp::Server.transport_for(current_user, ip_address: request.remote_ip).handle_request(request)

    self.status = status
    response.headers.merge!(headers)
    self.response_body = body
  end

  private

  attr_reader :current_user

  def authenticate_token!
    token = authenticate_with_http_token { |plaintext, _options| McpToken.authenticate(plaintext) }
    return request_http_token_authentication("Forge MCP") unless token

    token.record_use!
    @current_user = token.user
  end

  def require_staff!
    return if current_user.staff? && !current_user.is_banned? && !current_user.discarded? && nda_cleared?

    render json: { error: "Forge MCP is limited to staff with a signed NDA." }, status: :forbidden
  end
end
