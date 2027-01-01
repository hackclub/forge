require "test_helper"

class HackatimeBanCheckJobTest < ActiveJob::TestCase
  setup do
    @user = User.create!(avatar: "a", display_name: "Builder", email: "Builder@example.com", timezone: "UTC",
      slack_id: "UBUILDER", hca_id: "ident!builder", roles: [ "user" ])
  end

  def run_check(banned)
    was_enabled = HackatimeService.method(:enabled?)
    was_banned = HackatimeService.method(:banned_users)
    HackatimeService.define_singleton_method(:enabled?) { true }
    HackatimeService.define_singleton_method(:banned_users) { banned.respond_to?(:call) ? banned.call : banned }
    HackatimeBanCheckJob.perform_now
  ensure
    HackatimeService.define_singleton_method(:enabled?, was_enabled)
    HackatimeService.define_singleton_method(:banned_users, was_banned)
  end

  def entry(**attrs) = { slack_id: nil, hca_id: nil, email: nil }.merge(attrs)

  test "bans users matched by slack id, hca id or email" do
    [ { slack_id: "UBUILDER" }, { hca_id: "ident!builder" }, { email: "builder@EXAMPLE.com" } ].each do |match|
      @user.update!(is_banned: false, ban_reason: nil, hackatime_banned_at: nil)
      assert_enqueued_with(job: RevokeBannedUserAssetsJob, args: [ @user.id ]) { run_check([ entry(**match) ]) }
      assert_predicate @user.reload, :is_banned?
    end
  end

  test "leaves everyone else alone" do
    assert_no_enqueued_jobs { run_check([ entry, entry(slack_id: "UOTHER") ]) }
    assert_not @user.reload.is_banned?
    assert_equal 0, User.where(is_banned: true).count
  end

  test "does not re-ban someone staff unbanned" do
    @user.update!(hackatime_banned_at: 2.hours.ago)
    AuditEvent.create!(action: "user.unbanned", target: @user, created_at: 1.hour.ago)
    run_check([ entry(slack_id: "UBUILDER") ])
    assert_not @user.reload.is_banned?
  end

  test "changes nothing when hackatime fails" do
    @user.update!(hackatime_banned_at: 2.hours.ago)
    assert_raises(HackatimeService::Error) { run_check(-> { raise HackatimeService::Error, "down" }) }
    assert_not_nil @user.reload.hackatime_banned_at
    assert_not @user.is_banned?
  end

  test "removes coins and rejects open orders, once" do
    @user.update!(is_banned: true, ban_reason: "Banned on Hackatime")
    @user.coin_adjustments.create!(amount: 50, reason: "seed")
    order = @user.orders.create!(kind: "supercon_ticket", coin_cost: 20)
    2.times { RevokeBannedUserAssetsJob.perform_now(@user.id) }
    assert_predicate order.reload, :rejected?
    assert_equal 0, @user.reload.coin_balance
    assert_equal 2, @user.coin_adjustments.count
  end

  test "airtable refuses a banned owner's project" do
    @user.update!(is_banned: true)
    project = Project.create!(user: @user, name: "P")
    item = AirtableQueueItem.create!(project: project, table_name: "t", forge_id: "1", payload: {})
    assert_not item.send_to_airtable!(actor: nil)
    assert_predicate item, :failed?
  end
end
