require "test_helper"

class HackatimeServiceTest < ActiveSupport::TestCase
  def with_responses(responses)
    stubs = Faraday::Adapter::Test::Stubs.new
    responses.each { |verb, path, status, body| stubs.public_send(verb, path) { [ status, {}, body.to_json ] } }
    client = Faraday.new { |f| f.adapter(:test, stubs) }
    was_connection = HackatimeService.method(:connection)
    was_enabled = HackatimeService.method(:enabled?)
    HackatimeService.define_singleton_method(:connection) { client }
    HackatimeService.define_singleton_method(:enabled?) { true }
    yield
  ensure
    HackatimeService.define_singleton_method(:connection, was_connection)
    HackatimeService.define_singleton_method(:enabled?, was_enabled)
  end

  BATCH = { users: [
    { id: 1, slack_uid: "U1", hca_id: "ident!1", trust_level: "red" },
    { id: 2, slack_uid: "U2", hca_id: nil, trust_level: "blue" }
  ] }.freeze

  test "banned_users returns identities of red users only" do
    with_responses([
      [ :get, "banned_users", 200, { banned_users: [ { id: 1, email: "a@b.c" }, { id: 2, email: "d@e.f" } ] } ],
      [ :get, "user/info_batch", 200, BATCH ]
    ]) do
      assert_equal [ { slack_id: "U1", hca_id: "ident!1", email: "a@b.c" } ], HackatimeService.banned_users
    end
  end

  test "banned_users raises when hackatime errors" do
    with_responses([ [ :get, "banned_users", 500, {} ] ]) do
      assert_raises(HackatimeService::Error) { HackatimeService.banned_users }
    end
  end

  test "slack lookup only returns an exact slack id match" do
    with_responses([
      [ :post, "user/search_fuzzy", 200, { users: [ { id: 2 }, { id: 1 } ] } ],
      [ :get, "user/info_batch", 200, BATCH ]
    ]) do
      assert_equal 1, HackatimeService.get_user_by_slack_id("U1")
      assert_nil HackatimeService.get_user_by_slack_id("U9")
    end
  end
end
