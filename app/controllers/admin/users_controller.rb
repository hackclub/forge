class Admin::UsersController < Admin::ApplicationController
  before_action :require_users_permission!

  def index
    scope = policy_scope(User).includes(:projects)
    scope = scope.search(params[:query]) if params[:query].present?
    scope = scope.where("? = ANY(roles)", params[:role]) if params[:role].present?
    @pagy, @users = pagy(scope.order(created_at: :desc))

    render inertia: "Admin/Users/Index", props: {
      users: @users.map { |u| serialize_user_row(u) },
      pagy: pagy_props(@pagy),
      query: params[:query].to_s,
      role_filter: params[:role].to_s,
      available_roles: %w[user admin reviewer support fulfillment forge_ui]
    }
  end

  def show
    @user = User.find(params[:id])
    authorize @user
    @projects = @user.projects.includes(:ships).order(created_at: :desc)

    hackatime = current_user.has_permission?("hackatime") ? HackatimeService.get_trust_info(slack_id: @user.slack_id, email: @user.email) : nil

    render inertia: "Admin/Users/Show", props: {
      user: serialize_user_detail(@user),
      projects: @projects.map { |p| serialize_project_row(p) },
      notes: @user.user_notes.includes(:author).order(created_at: :desc).map { |n| serialize_note(n) },
      kudos: @user.kudos.includes(:author).order(created_at: :desc).map { |k| serialize_kudo(k) },
      badges: @user.badges.includes(:awarder).order(awarded_at: :desc).map { |b| serialize_badge(b) },
      coins: {
        balance: @user.coin_balance,
        earned: @user.coins_earned.round(2),
        spent: @user.coins_spent.round(2),
        adjusted: @user.coins_adjusted.round(2)
      },
      coin_adjustments: @user.coin_adjustments.includes(:actor).order(created_at: :desc).map { |a| serialize_adjustment(a) },
      hackatime: hackatime ? serialize_hackatime(hackatime) : nil,
      can: { destroy: policy(@user).destroy?, restore: policy(@user).restore?, adjust_coins: policy(@user).adjust_coins?, impersonate: @user.impersonatable_by?(current_user), nda_bypass: current_user.has_permission?("nda"), create_order: can_create_orders? },
      available_roles: %w[user admin reviewer support fulfillment forge_ui],
      available_permissions: User::AVAILABLE_PERMISSIONS,
      available_regions: HasRegion::REGIONS,
      available_guilds: User.guilds.keys,
      guilds_enabled: guilds_enabled?,
      badge_colors: Badge::COLORS,
      shop_items: can_create_orders? ? ShopItem.order(:name).pluck(:id, :name).map { |id, name| { id: id, name: name } } : nil
    }
  end

  def add_kudo
    @user = User.find(params[:id])
    authorize @user, :show?
    kudo = @user.kudos.create!(content: params[:content], author: current_user)
    audit!("user.kudo_added", target: @user, metadata: { kudo_id: kudo.id, content: kudo.content })
    redirect_to admin_user_path(@user), notice: "Kudos added."
  end

  def destroy_kudo
    @user = User.find(params[:id])
    authorize @user, :show?
    kudo = @user.kudos.find(params[:kudo_id])
    audit!("user.kudo_destroyed", target: @user, metadata: { kudo_id: kudo.id, content: kudo.content })
    kudo.destroy
    redirect_to admin_user_path(@user), notice: "Kudos deleted."
  end

  def add_badge
    @user = User.find(params[:id])
    authorize @user, :show?

    name = params[:name].to_s.strip
    if name.blank?
      redirect_to admin_user_path(@user), alert: "Badge needs a name."
      return
    end

    color = params[:color].to_s.presence_in(Badge::COLORS) || "orange"
    icon = params[:icon].to_s.strip.presence || "military_tech"

    badge = @user.badges.create!(
      awarder: current_user,
      name: name,
      description: params[:description].to_s.strip.presence,
      icon: icon,
      color: color,
      awarded_at: Time.current
    )
    audit!("user.badge_added", target: @user, metadata: { badge_id: badge.id, name: badge.name })
    redirect_to admin_user_path(@user), notice: "Badge awarded."
  end

  def destroy_badge
    @user = User.find(params[:id])
    authorize @user, :show?
    badge = @user.badges.find(params[:badge_id])
    audit!("user.badge_destroyed", target: @user, metadata: { badge_id: badge.id, name: badge.name, key: badge.key })
    badge.destroy
    redirect_to admin_user_path(@user), notice: "Badge removed."
  end

  def coin_history
    @user = User.find(params[:id])
    authorize @user, :show?

    render inertia: "Admin/Users/CoinHistory", props: {
      user: {
        id: @user.id,
        display_name: @user.display_name,
        avatar: @user.avatar
      },
      coins: {
        balance: @user.coin_balance,
        earned: @user.coins_earned.round(2),
        spent: @user.coins_spent.round(2),
        adjusted: @user.coins_adjusted.round(2)
      },
      entries: CoinHistory.new(@user).serialize
    }
  end

  def toggle_shop_unlocked
    @user = User.find(params[:id])
    authorize @user
    @user.update!(shop_unlocked: !@user.shop_unlocked)
    audit!("user.shop_unlocked_toggled", target: @user, metadata: { shop_unlocked: @user.shop_unlocked })
    redirect_to admin_user_path(@user), notice: @user.shop_unlocked? ? "#{@user.display_name}'s shop access unlocked." : "#{@user.display_name}'s shop access locked."
  end

  def toggle_maintenance_bypass
    @user = User.find(params[:id])
    authorize @user, :update?
    @user.update!(maintenance_bypass: !@user.maintenance_bypass)
    audit!("user.maintenance_bypass_toggled", target: @user, metadata: { maintenance_bypass: @user.maintenance_bypass })
    status = @user.maintenance_bypass? ? "can now bypass maintenance" : "no longer bypasses maintenance"
    redirect_to admin_user_path(@user), notice: "#{@user.display_name} #{status}."
  end

  def toggle_nda_bypass
    require_permission!("nda")
    @user = User.find(params[:id])
    authorize @user, :update?
    @user.update!(nda_bypass: !@user.nda_bypass)
    audit!("user.nda_bypass_toggled", target: @user, metadata: { nda_bypass: @user.nda_bypass })
    status = @user.nda_bypass? ? "can now bypass the NDA check" : "no longer bypasses the NDA check"
    redirect_to admin_user_path(@user), notice: "#{@user.display_name} #{status}."
  end

  def toggle_bypass_idv
    @user = User.find(params[:id])
    authorize @user, :update?
    @user.update!(bypass_idv: !@user.bypass_idv)
    audit!("user.bypass_idv_toggled", target: @user, metadata: { bypass_idv: @user.bypass_idv })
    status = @user.bypass_idv? ? "can now ship without IDV" : "must have IDV to ship"
    redirect_to admin_user_path(@user), notice: "#{@user.display_name} #{status}."
  end

  def sync_idv
    @user = User.find(params[:id])
    authorize @user, :update?

    identity = HcaService.identity(@user.hca_token)
    if identity.blank?
      redirect_to admin_user_path(@user), alert: "Couldn't reach HCA. Their token may have expired - they'll need to sign in again."
      return
    end

    unless @user.apply_hca_identity(identity)
      redirect_to admin_user_path(@user), alert: "HCA sent details we couldn't save: #{@user.errors.full_messages.to_sentence}"
      return
    end

    @user.refresh_profile_from_slack
    audit!("user.idv_synced", target: @user, metadata: { from: "hca" })
    redirect_to admin_user_path(@user), notice: "Refreshed #{@user.display_name}'s identity from HCA."
  end

  def generate_referral_code
    @user = User.find(params[:id])
    authorize @user, :update?

    loop do
      candidate = SecureRandom.alphanumeric(8).upcase
      unless User.exists?(referral_code: candidate)
        @user.update!(referral_code: candidate)
        break
      end
    end

    audit!("user.referral_code_generated", target: @user, metadata: { referral_code: @user.referral_code })
    redirect_to admin_user_path(@user), notice: "Referral code generated: #{@user.referral_code}"
  end

  def update_fulfillment_regions
    @user = User.find(params[:id])
    authorize @user, :update?
    regions = Array(params[:fulfillment_regions]).select(&:present?) & HasRegion::REGION_KEYS
    @user.update!(fulfillment_regions: regions)
    audit!("user.fulfillment_regions_updated", target: @user, metadata: { regions: regions })
    redirect_to admin_user_path(@user), notice: "Fulfillment regions updated."
  end

  def adjust_streak
    @user = User.find(params[:id])
    authorize @user, :update?

    delta = params[:delta].to_i
    reason = params[:reason].to_s.strip

    if delta.zero?
      redirect_to admin_user_path(@user), alert: "Delta must be non-zero."
      return
    end

    if reason.blank?
      redirect_to admin_user_path(@user), alert: "Provide a reason for the adjustment."
      return
    end

    applied = @user.adjust_streak!(delta)
    audit!("user.streak_adjusted", target: @user, metadata: { delta: delta, applied: applied, reason: reason, new_streak: @user.current_streak })
    redirect_to admin_user_path(@user), notice: "Adjusted #{@user.display_name}'s streak by #{applied}."
  end

  def adjust_coins
    @user = User.find(params[:id])
    authorize @user

    amount = params[:amount].to_f
    reason = params[:reason].to_s.strip

    if amount.zero?
      redirect_to admin_user_path(@user), alert: "Amount must be non-zero."
      return
    end

    if reason.blank?
      redirect_to admin_user_path(@user), alert: "Provide a reason for the adjustment."
      return
    end

    @user.coin_adjustments.create!(actor: current_user, amount: amount, reason: reason)
    audit!("user.coins_adjusted", target: @user, metadata: { amount: amount, reason: reason, new_balance: @user.coin_balance })
    redirect_to admin_user_path(@user), notice: "Adjusted #{@user.display_name}'s balance by #{amount}c."
  end

  def add_note
    @user = User.find(params[:id])
    authorize @user, :show?
    note = @user.user_notes.create!(content: params[:content], author: current_user)
    audit!("user.note_added", target: @user, metadata: { note_id: note.id, content: note.content })
    redirect_to admin_user_path(@user), notice: "Note added."
  end

  def destroy_note
    @user = User.find(params[:id])
    authorize @user, :show?
    note = @user.user_notes.find(params[:note_id])
    audit!("user.note_destroyed", target: @user, metadata: { note_id: note.id, content: note.content })
    note.destroy
    redirect_to admin_user_path(@user), notice: "Note deleted."
  end

  def destroy
    @user = User.find(params[:id])
    authorize @user
    name = @user.display_name
    if @user.discarded?
      audit!("user.destroyed", target: @user, label: name)
      @user.destroy
      redirect_to admin_users_path, notice: "User '#{name}' has been permanently deleted."
    else
      @user.discard
      audit!("user.soft_deleted", target: @user)
      redirect_to admin_users_path, notice: "User '#{name}' has been soft-deleted."
    end
  end

  def ban
    @user = User.find(params[:id])
    authorize @user, :destroy?
    reason = params[:ban_reason].to_s.strip
    if reason.blank?
      redirect_to admin_user_path(@user), alert: "You must provide a reason for banning."
      return
    end
    @user.update!(is_banned: true, ban_reason: reason)
    audit!("user.banned", target: @user, metadata: { reason: reason })
    FreezeBannedUserCardsJob.perform_later(@user.id)
    redirect_to admin_user_path(@user), notice: "#{@user.display_name} has been banned."
  end

  def unban
    @user = User.find(params[:id])
    authorize @user, :destroy?
    previous_reason = @user.ban_reason
    @user.update!(is_banned: false, ban_reason: nil)
    audit!("user.unbanned", target: @user, metadata: { previous_reason: previous_reason })
    redirect_to admin_user_path(@user), notice: "#{@user.display_name} has been unbanned."
  end

  def restore
    @user = User.find(params[:id])
    authorize @user
    @user.undiscard
    audit!("user.restored", target: @user)
    redirect_to admin_user_path(@user), notice: "User '#{@user.display_name}' has been restored."
  end

  def update_roles
    @user = User.find(params[:id])
    authorize @user, :update?

    unless current_user.superadmin?
      redirect_to admin_user_path(@user), alert: "Only superadmins can change roles."
      return
    end

    new_roles = params[:roles].select(&:present?)
    added_roles = new_roles - @user.roles
    removed_roles = @user.roles - new_roles
    @user.roles = new_roles
    added_roles.each { |role| @user.apply_default_permissions_for_role(role) }
    @user.save!
    audit!("user.roles_updated", target: @user, metadata: { added: added_roles, removed: removed_roles, current: new_roles })
    if (added_roles & SlackContributorsInviteJob::CONTRIBUTOR_ROLES).any?
      SlackContributorsInviteJob.perform_later(@user.id)
    end
    redirect_to admin_user_path(@user), notice: "Roles updated."
  end

  def update_permissions
    @user = User.find(params[:id])
    authorize @user, :update?

    unless current_user.superadmin?
      redirect_to admin_user_path(@user), alert: "Only superadmins can change permissions."
      return
    end

    requested = Array(params[:permissions]).select(&:present?)
    added = requested - @user.permissions
    removed = @user.permissions - requested
    @user.update!(permissions: requested)
    audit!("user.permissions_updated", target: @user, metadata: { added: added, removed: removed, current: requested })
    redirect_to admin_user_path(@user), notice: "Permissions updated."
  end

  def update_guild
    @user = User.find(params[:id])
    authorize @user, :update?

    unless FeatureFlag.enabled?("guilds") || current_user.admin?
      redirect_to admin_user_path(@user), alert: "Guilds are disabled."
      return
    end

    unless current_user.superadmin?
      redirect_to admin_user_path(@user), alert: "Only superadmins can change guilds."
      return
    end

    requested = params[:guild].to_s.presence
    if requested && !User.guilds.key?(requested)
      redirect_to admin_user_path(@user), alert: "Unknown guild."
      return
    end

    previous = @user.guild
    @user.update!(guild: requested)
    audit!("user.guild_updated", target: @user, metadata: { from: previous, to: requested })
    redirect_to admin_user_path(@user), notice: requested ? "Guild set to #{requested.titleize}." : "Guild cleared."
  end

  private

  def require_users_permission!
    require_permission!("users")
  end

  def serialize_user_row(user)
    {
      id: user.id,
      display_name: user.display_name,
      email: user.email,
      roles: user.roles,
      projects_count: user.projects.size,
      is_banned: user.is_banned,
      is_discarded: user.discarded?,
      created_at: user.created_at.strftime("%b %d, %Y")
    }
  end

  def serialize_user_detail(user)
    {
      id: user.id,
      display_name: user.display_name,
      email: user.email,
      avatar: user.avatar,
      roles: user.roles,
      permissions: user.permissions,
      timezone: user.timezone,
      is_banned: user.is_banned,
      ban_reason: user.ban_reason,
      shop_unlocked: user.shop_unlocked,
      maintenance_bypass: user.maintenance_bypass,
      nda_bypass: user.nda_bypass,
      verification_status: user.idv_display_status,
      bypass_idv: user.bypass_idv,
      idv_verified: user.idv_verified?,
      referral_code: user.referral_code,
      fulfillment_regions: user.fulfillment_regions,
      is_discarded: user.discarded?,
      discarded_at: user.discarded_at&.strftime("%b %d, %Y"),
      created_at: user.created_at.strftime("%B %d, %Y"),
      current_streak: user.current_streak,
      longest_streak: user.longest_streak,
      streak_freezes: user.streak_freezes,
      guild: user.guild
    }
  end

  def serialize_project_row(project)
    {
      id: project.id,
      name: project.name,
      ships_count: project.ships.size,
      created_at: project.created_at.strftime("%b %d, %Y")
    }
  end

  def serialize_hackatime(info)
    {
      username: info["username"],
      trust_level: info["trust_level"],
      suspected: info["suspected"],
      banned: info["banned"],
      total_coding_time: info.dig("stats", "total_coding_time"),
      days_active: info.dig("stats", "days_active"),
      last_heartbeat_at: info["last_heartbeat_at"] ? Time.at(info["last_heartbeat_at"]).strftime("%b %d, %Y") : nil
    }
  end

  def serialize_note(note)
    {
      id: note.id,
      content: note.content,
      author_name: note.author.display_name,
      author_avatar: note.author.avatar,
      created_at: note.created_at.strftime("%b %d, %Y %H:%M")
    }
  end

  def serialize_kudo(kudo)
    {
      id: kudo.id,
      content: kudo.content,
      author_name: kudo.author.display_name,
      author_avatar: kudo.author.avatar,
      created_at: kudo.created_at.strftime("%b %d, %Y")
    }
  end

  def serialize_badge(badge)
    {
      id: badge.id,
      key: badge.key,
      name: badge.name,
      description: badge.description,
      icon: badge.icon,
      color: badge.color,
      awarded_at: badge.awarded_at.strftime("%b %d, %Y"),
      awarder_name: badge.awarder&.display_name
    }
  end

  def serialize_adjustment(adj)
    {
      id: adj.id,
      amount: adj.amount.to_f,
      reason: adj.reason,
      actor_name: adj.actor&.display_name || "System",
      created_at: adj.created_at.strftime("%b %d, %Y %H:%M")
    }
  end

  def can_create_orders?
    current_user.superadmin? && current_user.has_permission?("orders")
  end
end
