#!/usr/bin/env ruby
# frozen_string_literal: true

# archive-podcast.rb — copy the Journey to Ukraine podcast off Buzzsprout.
#
# Reads the public Buzzsprout feed, downloads every episode's MP3 and the show
# artwork into the local mirror of the content.ofreport.com bucket, and writes
# data/podcast.json, which the /podcast/ page and /podcast/feed.xml render
# from. The feed is public, so no Buzzsprout login is needed.
#
#   ruby scripts/archive-podcast.rb [--dest ~/Sites/content.ofreport.com/ofr/podcast]
#
# Then upload the folder (Joshua runs this; the shell here has no AWS creds):
#
#   aws s3 cp ~/Sites/content.ofreport.com/ofr/podcast/ \
#     s3://content.ofreport.com/ofr/podcast/ --recursive --profile personal --acl public-read
#
# Re-runnable: a file already downloaded is kept. Episode GUIDs are copied from
# Buzzsprout unchanged, so after the 301 redirect podcast apps recognise the
# episodes they already have instead of listing 25 "new" ones. Lengths come
# from the downloaded files, not the feed, so the RSS enclosure sizes are exact.
#
# One-off by nature: once Buzzsprout is gone, data/podcast.json is the record.
#
# Ruby stdlib only.

require "fileutils"
require "json"
require "net/http"
require "optparse"
require "rexml/document"
require "time"
require "uri"

FEED_URL = "https://feeds.buzzsprout.com/1953515.rss"
DATA_FILE = File.expand_path("../data/podcast.json", __dir__)
ARTWORK_BASENAME = "journey-to-ukraine"

dest = File.expand_path("~/Sites/content.ofreport.com/ofr/podcast")
OptionParser.new do |o|
  o.banner = "Usage: archive-podcast.rb [--dest DIR]"
  o.on("--dest DIR", "Download folder (default: #{dest})") { |d| dest = File.expand_path(d) }
end.parse!

# GET with redirects (Buzzsprout serves MP3s through a redirect to its CDN).
# With a path, streams the body to disk via a .part file so an interrupted run
# never leaves a truncated file that a re-run would mistake for a finished one.
def fetch(url, path = nil, limit: 5)
  raise "too many redirects: #{url}" if limit.zero?

  uri = URI(url)
  Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
    http.request(Net::HTTP::Get.new(uri)) do |res|
      case res
      when Net::HTTPRedirection
        return fetch(URI.join(url, res["location"]).to_s, path, limit: limit - 1)
      when Net::HTTPSuccess
        return [res.body, res["content-type"]] unless path

        File.open("#{path}.part", "wb") { |f| res.read_body { |chunk| f.write(chunk) } }
        File.rename("#{path}.part", path)
        return [nil, res["content-type"]]
      else
        raise "#{res.code} for #{url}"
      end
    end
  end
end

def text(el, xpath)
  el.elements[xpath]&.text&.strip
end

FileUtils.mkdir_p(dest)
xml, = fetch(FEED_URL)
channel = REXML::Document.new(xml).root.elements["channel"]

# Show artwork. The Buzzsprout URL has no real extension, so name it from the
# content type.
art_url = channel.elements["itunes:image"].attributes["href"]
art_file = Dir[File.join(dest, "#{ARTWORK_BASENAME}.*")].first
unless art_file
  tmp = File.join(dest, ARTWORK_BASENAME)
  _, type = fetch(art_url, tmp)
  ext = type.to_s.include?("png") ? "png" : "jpg"
  art_file = "#{tmp}.#{ext}"
  File.rename(tmp, art_file)
end

category = channel.elements["itunes:category"]
show = {
  "title" => text(channel, "title"),
  "description" => text(channel, "description"),
  "author" => text(channel, "itunes:author"),
  "language" => text(channel, "language"),
  "guid" => text(channel, "podcast:guid"),
  "category" => category.attributes["text"],
  "subcategory" => category.elements["itunes:category"]&.attributes&.[]("text"),
  "image" => File.basename(art_file)
}

episodes = channel.get_elements("item").map do |item|
  enclosure = item.elements["enclosure"].attributes["url"]
  number = text(item, "itunes:episode").to_i
  slug = File.basename(URI(enclosure).path, ".mp3").sub(/\A\d+-/, "")
  file = format("jtu-%02d-%s.mp3", number, slug)
  path = File.join(dest, file)

  if File.exist?(path)
    puts "have  #{file}"
  else
    puts "fetch #{file}"
    fetch(enclosure, path)
  end

  {
    "number" => number,
    "title" => text(item, "title"),
    "date" => Time.rfc2822(text(item, "pubDate")).iso8601,
    "guid" => text(item, "guid"),
    "file" => file,
    "length" => File.size(path),
    "duration" => text(item, "itunes:duration").to_i,
    "summary" => text(item, "itunes:summary"),
    "notes" => text(item, "content:encoded")
  }
end

File.write(DATA_FILE, "#{JSON.pretty_generate({ "show" => show, "episodes" => episodes })}\n")
puts "#{episodes.size} episodes → #{DATA_FILE}"
puts "files in #{dest}"
