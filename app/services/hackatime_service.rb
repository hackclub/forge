require "faraday"
require "json"

module HackatimeService
  class Error < StandardError; end

  module_function

  BASE_URL = "https://hackatime.hackclub.com/api/admin/v1"
  BANNED_PAGE_SIZE = 1000
  BATCH_SIZE = 500

  def api_key
    ENV.fetch("HACKATIME_ADMIN_API_KEY", nil)
  end

  def enabled?
    api_key.present?
  end

  def get_user_by_email(email)
    return nil unless enabled?

    response = connection.post("user/get_user_by_email") do |req|
      req.body = { email: email }.to_json
    end

    return nil unless response.success?

    data = JSON.parse(response.body)
    data["user_id"]
  rescue StandardError => e
    Rails.logger.error("HackatimeService.get_user_by_email failed: #{e.message}")
    nil
  end

  def get_user_info(user_id)
    return nil unless enabled?

    response = connection.get("user/info", id: user_id)
    return nil unless response.success?

    JSON.parse(response.body).dig("user")
  rescue StandardError => e
    Rails.logger.error("HackatimeService.get_user_info failed: #{e.message}")
    nil
  end

  def get_user_by_slack_id(slack_id)
    return nil unless enabled? && slack_id.present?

    response = connection.post("user/search_fuzzy") do |req|
      req.body = { query: slack_id }.to_json
    end

    return nil unless response.success?

    ids = JSON.parse(response.body).fetch("users", []).pluck("id")
    return nil if ids.empty?

    get_users_batch(ids).find { |u| u["slack_uid"] == slack_id }&.dig("id")
  rescue StandardError => e
    Rails.logger.error("HackatimeService.get_user_by_slack_id failed: #{e.message}")
    nil
  end

  def get_user_projects(user_id)
    return [] unless enabled? && user_id.present?

    response = connection.get("user/projects", id: user_id)
    return [] unless response.success?

    JSON.parse(response.body).fetch("projects", []).map { |p|
      {
        name: p["name"],
        seconds: p["total_duration"].to_i,
        languages: Array(p["languages"]).map(&:to_s).reject(&:blank?),
        repo: p["repo"],
        last_heartbeat: p["last_heartbeat"]
      }
    }.reject { |p| p[:name].blank? }
  rescue StandardError => e
    Rails.logger.error("HackatimeService.get_user_projects failed: #{e.message}")
    []
  end

  def find_user_id(slack_id:, email:)
    get_user_by_email(email) || get_user_by_slack_id(slack_id)
  end

  def get_trust_info(slack_id:, email:)
    return nil unless enabled?

    user_id = get_user_by_slack_id(slack_id) || get_user_by_email(email)
    return nil unless user_id

    get_user_info(user_id)
  end

  def banned_users
    listed = []
    loop do
      page = get_json!("banned_users", limit: BANNED_PAGE_SIZE, offset: listed.size).fetch("banned_users")
      listed.concat(page)
      break if page.size < BANNED_PAGE_SIZE
    end

    emails = listed.to_h { |u| [ u["id"], u["email"] ] }
    listed.pluck("id").each_slice(BATCH_SIZE).flat_map { |ids| get_users_batch(ids) }
      .select { |u| u["trust_level"] == "red" }
      .map { |u| { slack_id: u["slack_uid"], hca_id: u["hca_id"], email: emails[u["id"]] } }
  end

  def get_users_batch(ids)
    get_json!("user/info_batch", ids: ids.join(",")).fetch("users")
  end

  def get_json!(path, **params)
    response = connection.get(path, params)
    raise Error, "Hackatime #{path} failed (#{response.status})" unless response.success?

    JSON.parse(response.body)
  end

  def connection
    @connection = nil if Rails.env.test?
    @connection ||= Faraday.new(url: BASE_URL) do |f|
      f.headers["Authorization"] = "Bearer #{api_key}"
      f.headers["Content-Type"] = "application/json"
      f.adapter Faraday.default_adapter
      f.options.timeout = 10
      f.options.open_timeout = 5
    end
  end
end
