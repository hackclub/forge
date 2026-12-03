require "test_helper"

class FetchReadmeJobTest < ActiveSupport::TestCase
  def with_cdn(enabled:, mirror:)
    orig_enabled = HcCdnService.method(:enabled?)
    orig_mirror = HcCdnService.method(:mirror)
    HcCdnService.define_singleton_method(:enabled?) { enabled }
    HcCdnService.define_singleton_method(:mirror) { |url| mirror.call(url) }
    yield
  ensure
    HcCdnService.define_singleton_method(:enabled?, orig_enabled)
    HcCdnService.define_singleton_method(:mirror, orig_mirror)
  end

  test "upload_images_to_cdn caps how many images it mirrors in one pass" do
    job = FetchReadmeJob.new
    calls = 0
    over_cap = FetchReadmeJob::MAX_MIRRORED_IMAGES + 15
    markdown = (1..over_cap).map { |i| "![pic](https://example.com/#{i}.png)" }.join("\n")

    result = with_cdn(enabled: true, mirror: ->(_url) { calls += 1; "https://cdn.hackclub.com/x.png" }) do
      job.send(:upload_images_to_cdn, markdown)
    end

    assert_equal FetchReadmeJob::MAX_MIRRORED_IMAGES, calls, "should stop mirroring past the cap"
    assert_includes result, "https://example.com/#{FetchReadmeJob::MAX_MIRRORED_IMAGES + 1}.png"
  end

  test "upload_images_to_cdn falls back to the original url when mirroring fails" do
    job = FetchReadmeJob.new
    result = with_cdn(enabled: true, mirror: ->(_url) { nil }) do
      job.send(:upload_images_to_cdn, "![pic](https://example.com/a.png)")
    end
    assert_equal "![pic](https://example.com/a.png)", result
  end

  test "upload_images_to_cdn is a no-op when the CDN is disabled" do
    job = FetchReadmeJob.new
    markdown = "![pic](https://example.com/a.png)"
    result = with_cdn(enabled: false, mirror: ->(_url) { flunk("must not mirror when disabled") }) do
      job.send(:upload_images_to_cdn, markdown)
    end
    assert_equal markdown, result
  end

  test "valid_raw_url? only allows https links on known raw hosts" do
    assert FetchReadmeJob.valid_raw_url?("https://raw.githubusercontent.com/a/b/main/README.md")
    assert FetchReadmeJob.valid_raw_url?("https://gitlab.com/a/b/-/raw/main/README.md")
    assert_not FetchReadmeJob.valid_raw_url?("http://raw.githubusercontent.com/a/b/main/README.md")
    assert_not FetchReadmeJob.valid_raw_url?("https://169.254.169.254/latest/meta-data")
    assert_not FetchReadmeJob.valid_raw_url?("https://raw.githubusercontent.com.evil.com/x")
    assert_not FetchReadmeJob.valid_raw_url?("not a url")
  end

  test "fetch_raw rewrites relative images against the link's directory" do
    job = FetchReadmeJob.new
    response = Net::HTTPOK.new("1.1", "200", "OK")
    response.instance_variable_set(:@read, true)
    response.instance_variable_set(:@body, "# Hi\n![pic](img/a.png)")
    job.define_singleton_method(:get_response) { |_url| response }

    result = job.send(:fetch_raw, "https://raw.githubusercontent.com/a/b/main/docs/README.md")
    assert_includes result[:content], "![pic](https://raw.githubusercontent.com/a/b/main/docs/img/a.png)"
  end
end
