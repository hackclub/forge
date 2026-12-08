class Admin::OrdersController < Admin::ApplicationController
  MANUAL_KINDS = %w[shop_item direct_grant supercon_ticket flight_reimbursement].freeze

  before_action :require_orders_permission!
  before_action :require_superadmin!, only: :create
  before_action :set_order, only: [ :show, :approve, :reject, :fulfill, :create_grant, :reassign, :shipping_screenshot ]

  def index
    scope = Order.includes(:user, :project, :shop_item, :reviewer, :assigned_to).order(created_at: :desc)
    if params.key?(:status)
      scope = scope.where(status: params[:status]) if params[:status].present?
    else
      scope = scope.where(status: :pending)
    end
    scope = scope.where(kind: params[:kind]) if params[:kind].present?
    scope = scope.where(region: params[:region]) if params[:region].present?
    scope = scope.where(assigned_to_id: current_user.id) if params[:assigned_to] == "me"

    scope = scope.where(shop_item_id: params[:shop_item_id]) if params[:shop_item_id].present?

    search_term = params[:search].to_s.strip
    if search_term.present?
      scope = scope
        .where("users.display_name ILIKE :term OR orders.hcb_grant_link ILIKE :term", term: "%#{search_term}%")
        .references(:user)
    end

    @pagy, @orders = pagy(scope, limit: 50)

    render inertia: "Admin/Orders/Index", props: {
      orders: @orders.map { |o| serialize_row(o) },
      pagy: pagy_props(@pagy),
      filters: {
        status: params.key?(:status) ? params[:status].to_s : "pending",
        kind: params[:kind].to_s,
        region: params[:region].to_s,
        assigned_to: params[:assigned_to].to_s,
        shop_item_id: params[:shop_item_id].to_s,
        search: search_term
      },
      counts: {
        all: Order.count,
        pending: Order.pending.count,
        approved: Order.approved.count,
        fulfilled: Order.fulfilled.count,
        rejected: Order.rejected.count
      },
      regions: HasRegion::REGIONS,
      fulfillment_users: fulfillment_users_list,
      shop_items: ShopItem.order(:name).pluck(:id, :name).map { |id, name| { id: id, name: name } }
    }
  end

  def show
    render inertia: "Admin/Orders/Show", props: {
      order: serialize_detail(@order),
      warnings: build_warnings(@order),
      regions: HasRegion::REGIONS,
      fulfillment_users: fulfillment_users_list,
      previous_grants: previous_grants(@order),
      hcb_connected: HcbService.connected?
    }
  end

  def create
    user = User.find(params[:user_id])
    kind = params[:kind].to_s

    unless MANUAL_KINDS.include?(kind)
      redirect_back fallback_location: admin_user_path(user), alert: "Invalid order type."
      return
    end

    order = build_manual_order(user, kind)

    if order.save
      audit!("order.created", target: order, label: order.kind_label, metadata: {
        kind: kind,
        manual: true,
        for_user_id: user.id,
        coin_cost: order.coin_cost.to_f,
        amount_usd: order.amount_usd&.to_f,
        shop_item_id: order.shop_item_id,
        project_id: order.project_id,
        quantity: order.quantity
      })
      redirect_to admin_order_path(order), notice: "Order created for #{user.display_name}."
    else
      redirect_back fallback_location: admin_user_path(user), alert: order.errors.full_messages.join(", ")
    end
  end

  def approve
    if @order.pending?
      @order.update!(status: :approved, reviewer: current_user, reviewed_at: Time.current, review_notes: params[:review_notes].to_s.strip.presence)
      audit!("order.approved", target: @order, label: @order.kind_label, metadata: { amount_usd: @order.amount_usd.to_f, coin_cost: @order.coin_cost.to_f })
      FulfillmentNotifyJob.perform_later(@order.id)
    end
    redirect_to admin_order_path(@order), notice: "Order approved."
  end

  def reject
    notes = params[:review_notes].to_s.strip
    if notes.blank?
      redirect_to admin_order_path(@order), alert: "Provide a reason when rejecting."
      return
    end

    @order.update!(status: :rejected, reviewer: current_user, reviewed_at: Time.current, review_notes: notes)
    audit!("order.rejected", target: @order, label: @order.kind_label, metadata: { reason: notes, coin_cost: @order.coin_cost.to_f })
    FulfillmentNotifyJob.perform_later(@order.id)
    OrderDmJob.perform_later(@order.id)
    redirect_to admin_order_path(@order), notice: "Order rejected. Coins refunded to user."
  end

  def fulfill
    method = if @order.referral_pin?
      "physical_product"
    elsif @order.shop_item?
      params[:fulfillment_method].to_s.presence || "grant"
    else
      "grant"
    end

    case method
    when "physical_product"
      screenshot = params[:shipping_screenshot]
      unless screenshot.respond_to?(:read)
        redirect_to admin_order_path(@order), alert: "Attach a shipping screenshot before marking fulfilled."
        return
      end

      @order.shipping_screenshot.attach(screenshot)
      unless Order::ALLOWED_SCREENSHOT_CONTENT_TYPES.include?(@order.shipping_screenshot.content_type)
        @order.shipping_screenshot.purge
        redirect_to admin_order_path(@order), alert: "Unsupported file type. Upload a PNG, JPEG, GIF, WEBP, BMP, TIFF, HEIC, or AVIF image."
        return
      end

      @order.update!(
        status: :fulfilled,
        fulfillment_method: "physical_product",
        hcb_grant_link: nil,
        fulfilled_at: Time.current,
        reviewer: @order.reviewer || current_user
      )
      audit!("order.fulfilled", target: @order, label: @order.kind_label, metadata: { fulfillment_method: "physical_product" })
    else
      grant_link = params[:hcb_grant_link].to_s.strip
      if grant_link.blank?
        redirect_to admin_order_path(@order), alert: "Paste the HCB grant link before marking fulfilled."
        return
      end

      @order.update!(
        status: :fulfilled,
        fulfillment_method: @order.shop_item? ? "grant" : nil,
        hcb_grant_link: grant_link,
        fulfilled_at: Time.current,
        reviewer: @order.reviewer || current_user
      )
      audit!("order.fulfilled", target: @order, label: @order.kind_label, metadata: { hcb_grant_link: grant_link })
    end

    FulfillmentNotifyJob.perform_later(@order.id)
    OrderDmJob.perform_later(@order.id)
    redirect_to admin_order_path(@order), notice: "Order marked fulfilled."
  end

  def create_grant
    grant = nil
    @order.with_lock do
      next unless @order.approved?

      grant = HcbService.create_card_grant!(@order)
      @order.update!(
        status: :fulfilled,
        fulfillment_method: @order.shop_item? ? "grant" : nil,
        hcb_grant_link: grant[:link],
        fulfilled_at: Time.current,
        reviewer: @order.reviewer || current_user
      )
    end

    if grant.nil?
      redirect_to admin_order_path(@order), alert: "Only approved orders can be fulfilled."
      return
    end

    audit!("order.fulfilled", target: @order, label: @order.kind_label, metadata: {
      hcb_grant_link: grant[:link],
      hcb_card_grant_id: grant[:id],
      amount_cents: grant[:amount_cents],
      via: "hcb_api"
    })
    FulfillmentNotifyJob.perform_later(@order.id)
    OrderDmJob.perform_later(@order.id)
    redirect_to admin_order_path(@order), notice: "HCB grant created and order marked fulfilled."
  rescue HcbService::Error => e
    redirect_to admin_order_path(@order), alert: e.message
  rescue StandardError
    Rails.logger.error("HCB grant #{grant[:link]} was created for order ##{@order.id} but the order could not be updated") if grant
    raise
  end

  def shipping_screenshot
    blob = @order.shipping_screenshot
    unless blob.attached?
      redirect_to admin_order_path(@order), alert: "No shipping screenshot on file."
      return
    end

    disposition = Order::ALLOWED_SCREENSHOT_CONTENT_TYPES.include?(blob.content_type) ? "inline" : "attachment"
    send_data blob.download, type: blob.content_type, disposition: disposition, filename: blob.filename.to_s
  end

  def reassign
    assignee_id = params[:assigned_to_id].presence
    if assignee_id
      assignee = User.find(assignee_id)
      @order.update!(assigned_to: assignee)
      audit!("order.reassigned", target: @order, metadata: { assigned_to_id: assignee.id, assigned_to_name: assignee.display_name })
      FulfillmentNotifyJob.perform_later(@order.id)
      redirect_to admin_order_path(@order), notice: "Order reassigned to #{assignee.display_name}."
    else
      @order.update!(assigned_to: nil)
      audit!("order.unassigned", target: @order)
      FulfillmentNotifyJob.perform_later(@order.id)
      redirect_to admin_order_path(@order), notice: "Order unassigned."
    end
  end

  private

  def set_order
    @order = Order.find(params[:id])
  end

  def require_orders_permission!
    require_permission!("orders")
  end

  def require_superadmin!
    require_permission!("superadmin")
  end

  def build_manual_order(user, kind)
    order = user.orders.build(
      kind: kind,
      created_by: current_user,
      coin_cost: params[:coin_cost].to_s.to_d,
      quantity: [ params[:quantity].to_i, 1 ].max,
      description: params[:description].to_s.strip.presence
    )

    case kind
    when "shop_item"
      order.shop_item = ShopItem.find_by(id: params[:shop_item_id])
      order.region = user.region || "rest_of_world"
    when "direct_grant"
      order.project = user.projects.kept.find_by(id: params[:project_id])
      order.amount_usd = params[:amount_usd].to_s.to_d
    when "flight_reimbursement"
      order.amount_usd = Order::FLIGHT_REIMBURSEMENT_USD * order.quantity
    end

    order
  end

  def serialize_row(order)
    {
      id: order.id,
      kind: order.kind,
      kind_label: order.kind_label,
      status: order.status,
      quantity: order.quantity,
      amount_usd: order.amount_usd&.to_f,
      coin_cost: order.coin_cost.to_f,
      user_id: order.user_id,
      user_display_name: order.user.display_name,
      project_id: order.project_id,
      project_name: order.project&.name,
      shop_item_image: order.shop_item&.image_url,
      needs_attention: order.shop_item? && (!order.user.can_buy_shop_items? || ungranted_projects(order.user).any?),
      region: order.region,
      assigned_to_id: order.assigned_to_id,
      assigned_to_name: order.assigned_to&.display_name,
      created_at: order.created_at.strftime("%b %d, %Y %H:%M")
    }
  end

  def serialize_detail(order)
    {
      id: order.id,
      kind: order.kind,
      kind_label: order.kind_label,
      status: order.status,
      quantity: order.quantity,
      amount_usd: order.amount_usd&.to_f,
      coin_cost: order.coin_cost.to_f,
      description: order.description,
      review_notes: order.review_notes,
      hcb_grant_link: order.hcb_grant_link,
      fulfillment_method: order.fulfillment_method,
      shipping_screenshot_url: shipping_screenshot_url(order),
      internal_order_link: order.shop_item&.internal_order_link,
      internal_price_usd: order.shop_item&.internal_price_usd&.to_f,
      grant_purpose: order.grant_purpose,
      grant_description: order.grant_description,
      user_id: order.user_id,
      user_display_name: order.user.display_name,
      user_avatar: order.user.avatar,
      user_email: order.user.email,
      user_balance: order.user.coin_balance,
      project_id: order.project_id,
      project_name: order.project&.name,
      shop_item_id: order.shop_item_id,
      shop_item_name: order.shop_item&.name,
      shop_item_image: order.shop_item&.image_url,
      region: order.region,
      assigned_to_id: order.assigned_to_id,
      assigned_to_name: order.assigned_to&.display_name,
      reviewer_name: order.reviewer&.display_name,
      reviewed_at: order.reviewed_at&.strftime("%b %d, %Y %H:%M"),
      fulfilled_at: order.fulfilled_at&.strftime("%b %d, %Y %H:%M"),
      created_at: order.created_at.strftime("%b %d, %Y %H:%M"),
      shipping_address: shipping_address(order)
    }
  end

  def shipping_screenshot_url(order)
    return nil unless order.shipping_screenshot.attached?

    shipping_screenshot_admin_order_path(order)
  end

  def shipping_address(order)
    return nil unless order.physical?

    user = order.user
    return nil if user.address_line1.blank?

    {
      recipient_name: [ user.first_name, user.last_name ].compact_blank.join(" ").presence || user.display_name,
      address_line1: user.address_line1,
      address_line2: user.address_line2,
      city: user.city,
      state: user.state,
      postal_code: user.postal_code,
      country: user.country,
      phone_number: user.phone_number
    }
  end

  def build_warnings(order)
    warnings = []

    if order.shop_item?
      unless order.user.can_buy_shop_items?
        warnings << {
          severity: "warning",
          message: "#{order.user.display_name} hasn't marked any project as built yet. They should redeem a direct grant and build it before spending coins on shop items."
        }
      end

      ungranted = ungranted_projects(order.user)
      ungranted.each do |project|
        warnings << {
          severity: "warning",
          message: "Project '#{project.name}' has no direct hardware grant yet. Make sure they're not buying fun stuff before funding their project."
        }
      end
    end

    warnings
  end

  def previous_grants(order)
    Order.fulfilled
      .where(user_id: order.user_id)
      .where.not(id: order.id)
      .where.not(hcb_grant_link: [ nil, "" ])
      .includes(:project, :shop_item)
      .order(fulfilled_at: :desc)
      .map { |o|
        {
          id: o.id,
          kind_label: o.kind_label,
          project_name: o.project&.name,
          amount_usd: o.amount_usd&.to_f,
          hcb_grant_link: o.hcb_grant_link,
          fulfilled_at: o.fulfilled_at&.strftime("%b %d, %Y")
        }
      }
  end

  def ungranted_projects(user)
    user.projects.kept.approved.reject(&:has_fulfilled_direct_grant?)
  end

  def fulfillment_users_list
    User.where("'fulfillment' = ANY(roles)").order(:display_name).map { |u|
      { id: u.id, display_name: u.display_name }
    }
  end
end
