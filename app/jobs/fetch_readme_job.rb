class FetchReadmeJob < ApplicationJob
  queue_as :default

  README_CANDIDATES = %w[README.md readme.md README.MD Readme.md README.markdown README.rst README.txt README].freeze
  OPEN_TIMEOUT = 5
  READ_TIMEOUT = 10
  MAX_MIRRORED_IMAGES = 25
  MAX_RAW_README_BYTES = 1.megabyte
  RAW_README_HOSTS = %w[raw.githubusercontent.com gist.githubusercontent.com gitlab.com codeberg.org].freeze

  def self.valid_raw_url?(url)
    uri = URI.parse(url.to_s.strip)
    uri.is_a?(URI::HTTPS) && RAW_README_HOSTS.include?(uri.host&.downcase)
  rescue URI::InvalidURIError
    false
  end

  def perform(project_id, mirror: true, raw_url: nil)
    project = Project.find_by(id: project_id)
    repo_link = project&.repo_link.to_s.strip
    return if project.nil? || (repo_link.blank? && raw_url.blank?)

    result =
      if raw_url.present?
        fetch_raw(raw_url.strip)
      elsif (m = repo_link.match(%r{github\.com/([^/?#\s]+)/([^/?#\s]+?)(?:\.git)?(?:/(tree|blob)/([^/?#\s]+)/?([^?#\s]*))?(?:[/?#\s]|$)}))
        dir = m[3] == "blob" ? File.dirname(m[5].to_s) : m[5].to_s
        fetch_github(m[1], m[2], ref: m[4], dir: dir.delete_suffix("/").sub(/\A\.\z/, ""))
      elsif (m = repo_link.match(%r{gitlab\.com/([^?#\s]+?)(?:\.git)?(?:/-/[^?#\s]*)?/?(?:[?#\s]|$)}))
        fetch_gitlab(m[1].chomp("/"))
      end
    return unless result

    content = mirror ? upload_images_to_cdn(result[:content]) : result[:content]
    project.update!(readme_cache: content, readme_fetched_at: Time.current)
  rescue StandardError => e
    Rails.logger.error("FetchReadmeJob failed: #{e.class}: #{e.message}")
  end

  private

  def get_response(url)
    uri = URI(url)
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = uri.scheme == "https"
    http.open_timeout = OPEN_TIMEOUT
    http.read_timeout = READ_TIMEOUT
    request = Net::HTTP::Get.new(uri.request_uri)
    if uri.host == "api.github.com"
      token = ENV["GITHUB_TOKEN"].to_s
      request["Authorization"] = "Bearer #{token}" if token.present?
    end
    response = http.request(request)
    if uri.host == "api.github.com" && !response.is_a?(Net::HTTPSuccess)
      Rails.logger.warn("FetchReadmeJob: #{response.code} from #{uri.host}#{uri.path}")
    end
    response
  end

  def fetch_raw(url)
    return nil unless self.class.valid_raw_url?(url)

    response = get_response(url)
    return nil unless response.is_a?(Net::HTTPSuccess)
    return nil if response.body.to_s.bytesize > MAX_RAW_README_BYTES

    content = response.body.to_s.force_encoding("UTF-8").scrub
    return nil if content.blank?

    uri = URI(url)
    raw_base = "#{uri.scheme}://#{uri.host}#{File.dirname(uri.path)}".delete_suffix("/")
    { content: rewrite_relative_urls(content, raw_base) }
  end

  def fetch_github(owner, repo, ref: nil, dir: nil)
    (ref.present? && fetch_github_readme(owner, repo, ref: ref, dir: dir)) || fetch_github_readme(owner, repo)
  end

  def fetch_github_readme(owner, repo, ref: nil, dir: nil)
    response = get_response(github_readme_url(owner, repo, ref: ref, dir: dir))
    return nil unless response.is_a?(Net::HTTPSuccess)

    data = JSON.parse(response.body)
    raw = data["content"]
    return nil unless raw

    content = Base64.decode64(raw).force_encoding("UTF-8").scrub
    branch = ref.presence || fetch_github_default_branch(owner, repo) || "main"
    readme_dir = File.dirname(data["path"].to_s)
    raw_base = "https://raw.githubusercontent.com/#{owner}/#{repo}/#{branch}"
    raw_base += "/#{readme_dir}" unless readme_dir == "."
    { content: rewrite_relative_urls(content, raw_base) }
  end

  def github_readme_url(owner, repo, ref: nil, dir: nil)
    url = "https://api.github.com/repos/#{owner}/#{repo}/readme"
    url += "/#{dir}" if dir.present?
    url += "?ref=#{CGI.escape(ref)}" if ref.present?
    url
  end

  def fetch_github_default_branch(owner, repo)
    response = get_response("https://api.github.com/repos/#{owner}/#{repo}")
    return nil unless response.is_a?(Net::HTTPSuccess)
    JSON.parse(response.body)["default_branch"]
  rescue StandardError
    nil
  end

  def fetch_gitlab(path)
    encoded = CGI.escape(path)
    info = gitlab_get_json("https://gitlab.com/api/v4/projects/#{encoded}")
    return nil unless info

    branch = info["default_branch"] || "main"
    README_CANDIDATES.each do |name|
      url = "https://gitlab.com/api/v4/projects/#{encoded}/repository/files/#{CGI.escape(name)}/raw?ref=#{CGI.escape(branch)}"
      response = get_response(url)
      next unless response.is_a?(Net::HTTPSuccess)

      raw_base = "https://gitlab.com/#{path}/-/raw/#{branch}"
      return { content: rewrite_relative_urls(response.body.force_encoding("UTF-8").scrub, raw_base) }
    end
    nil
  end

  def gitlab_get_json(url)
    response = get_response(url)
    return nil unless response.is_a?(Net::HTTPSuccess)
    JSON.parse(response.body)
  rescue StandardError
    nil
  end

  def rewrite_relative_urls(content, raw_base)
    content
      .gsub(/!\[([^\]]*)\]\((?!https?:\/\/)([^)]+)\)/) { "![#{$1}](#{raw_base}/#{$2})" }
      .gsub(/<img\s([^>]*?)src=["'](?!https?:\/\/)([^"']+)["']/) { "<img #{$1}src=\"#{raw_base}/#{$2}\"" }
  end

  def upload_images_to_cdn(content)
    return content unless HcCdnService.enabled?

    mirrored = 0
    mirror_one = lambda do |url|
      return url if mirrored >= MAX_MIRRORED_IMAGES
      mirrored += 1
      HcCdnService.mirror(url) || url
    end

    content = content.gsub(/!\[([^\]]*)\]\((https?:\/\/[^)]+)\)/) do
      alt, url = $1, $2
      "![#{alt}](#{mirror_one.call(url)})"
    end

    content.gsub(/<img\s([^>]*?)src=["'](https?:\/\/[^"']+)["']/) do
      attrs, url = $1, $2
      "<img #{attrs}src=\"#{mirror_one.call(url)}\""
    end
  end
end
