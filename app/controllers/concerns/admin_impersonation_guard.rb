module AdminImpersonationGuard
  extend ActiveSupport::Concern

  included do
    before_action :block_admin_writes_while_impersonating!
  end

  private

  def block_admin_writes_while_impersonating!
    return unless impersonating?
    return if request.get? || request.head?

    redirect_back fallback_location: main_app.admin_root_path, status: :see_other, alert: "Admin actions are read-only while viewing as someone else."
  end
end
