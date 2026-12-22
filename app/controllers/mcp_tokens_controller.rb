class McpTokensController < ApplicationController
  before_action :block_while_impersonating!

  def create
    token = McpToken.new(name: params[:name].to_s.strip, user: current_user)
    authorize token

    if token.save
      audit!("mcp_token.created", target: token)
      flash[:mcp_token] = token.plaintext
      redirect_to settings_path, notice: "Token created. Copy it now, you won't see it again."
    else
      redirect_to settings_path, alert: token.errors.full_messages.join(", ")
    end
  end

  def destroy
    token = McpToken.find(params[:id])
    authorize token

    token.destroy!
    audit!("mcp_token.revoked", target: token)
    redirect_to settings_path, notice: "Token revoked."
  end

  private

  def block_while_impersonating!
    redirect_to settings_path, alert: "You can't manage MCP tokens while viewing as someone else." if impersonating?
  end
end
