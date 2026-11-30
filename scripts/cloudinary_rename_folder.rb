#!/usr/bin/env ruby
# frozen_string_literal: true

# Renames a post's Cloudinary folder so it matches the post slug, and rewrites
# every URL that points at it.
#
# On this account the folder path is part of each image's public ID (and so of
# its delivery URL), so a folder rename means renaming every asset in it and
# updating the content that references them. Renaming the folder by hand in the
# Media Library would break the post's images.
#
# Usage (dry run by default; nothing changes without --apply):
#   CLOUDINARY_API_KEY=... CLOUDINARY_API_SECRET=... \
#     ruby scripts/cloudinary_rename_folder.rb OLD_SLUG NEW_SLUG [--apply]
#
# With 1Password (references live in ~/.secrets/secrets.env), the secret is
# injected only into this one process:
#   op run --env-file ~/.secrets/secrets.env -- \
#     ruby scripts/cloudinary_rename_folder.rb 2026-12-02-not-forgotten 2026-12-01-not-forgotten --apply

require "digest"
require "json"
require "net/http"
require "uri"

ROOT_FOLDER = "OFReport"
CONTENT_GLOBS = ["content/**/*.md", "data/**/*.json"].freeze

old_slug, new_slug = ARGV.reject { |a| a.start_with?("--") }
apply = ARGV.include?("--apply")
abort "usage: #{$PROGRAM_NAME} OLD_SLUG NEW_SLUG [--apply]" unless old_slug && new_slug

API_KEY = ENV.fetch("CLOUDINARY_API_KEY") { abort "CLOUDINARY_API_KEY is not set" }
API_SECRET = ENV.fetch("CLOUDINARY_API_SECRET") { abort "CLOUDINARY_API_SECRET is not set" }
CLOUD = "dnkvsijzu"
API = "https://api.cloudinary.com/v1_1/#{CLOUD}"

old_folder = "#{ROOT_FOLDER}/#{old_slug}"
new_folder = "#{ROOT_FOLDER}/#{new_slug}"

def request(method, url, form = nil, basic_auth: true)
  uri = URI(url)
  req = Net::HTTP.const_get(method.capitalize).new(uri)
  req.basic_auth(API_KEY, API_SECRET) if basic_auth
  req.set_form_data(form) if form
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(req) }
  body = res.body.to_s.empty? ? {} : JSON.parse(res.body)
  abort "#{method.upcase} #{uri.path} failed (#{res.code}): #{body.dig('error', 'message') || res.body}" unless res.is_a?(Net::HTTPSuccess)
  body
end

# Upload API calls are signed: SHA-1 of the sorted params plus the secret.
def signed(params)
  params = params.merge(timestamp: Time.now.to_i.to_s)
  to_sign = params.sort.map { |k, v| "#{k}=#{v}" }.join("&")
  params.merge(api_key: API_KEY, signature: Digest::SHA1.hexdigest(to_sign + API_SECRET))
end

def list_assets(folder)
  assets = []
  cursor = nil
  loop do
    query = URI.encode_www_form({ prefix: "#{folder}/", max_results: 500, next_cursor: cursor }.compact)
    page = request(:get, "#{API}/resources/image/upload?#{query}")
    assets.concat(page["resources"])
    break unless (cursor = page["next_cursor"])
  end
  assets
end

assets = list_assets(old_folder)
abort "No assets found under #{old_folder}/" if assets.empty?
# Accounts in "dynamic folders" mode track the Media Library folder separately
# from the public ID; those need the folder itself moved as well.
dynamic_folders = assets.first.key?("asset_folder")

files = CONTENT_GLOBS.flat_map { |g| Dir.glob(g) }.select { |f| File.read(f).include?("#{old_folder}/") }

puts "#{assets.size} assets: #{old_folder}/ -> #{new_folder}/"
puts "Folder mode: #{dynamic_folders ? 'dynamic (folder moved too)' : 'fixed'}"
puts "Files to rewrite: #{files.empty? ? '(none)' : files.join(', ')}"
unless apply
  assets.each { |a| puts "  #{a['public_id']}" }
  puts "\nDry run. Re-run with --apply to make these changes."
  exit
end

assets.each do |asset|
  to_id = asset["public_id"].sub("#{old_folder}/", "#{new_folder}/")
  request(:post, "#{API}/image/rename",
          signed(from_public_id: asset["public_id"], to_public_id: to_id, invalidate: "true"),
          basic_auth: false)
  puts "  renamed #{to_id}"
end

if dynamic_folders
  request(:put, "#{API}/folders/#{URI.encode_www_form_component(old_folder).gsub('%2F', '/')}", { to_folder: new_folder })
  puts "  moved Media Library folder"
else
  # In fixed mode the old folder lingers empty; removing it is best-effort.
  begin
    request(:delete, "#{API}/folders/#{old_folder}")
    puts "  deleted empty folder #{old_folder}"
  rescue SystemExit
    warn "  (could not delete #{old_folder}; remove it in the Media Library if it lingers)"
  end
end

files.each do |f|
  File.write(f, File.read(f).gsub("#{old_folder}/", "#{new_folder}/"))
  puts "  rewrote #{f}"
end

# Prove every rewritten reference resolves before anyone commits. Matches both
# full cover URLs and the bare public IDs used in figure shortcodes.
ids = files.flat_map { |f| File.read(f).scan(%r{#{Regexp.escape(new_folder)}/[\w.-]+}) }.uniq
broken = ids.reject do |id|
  uri = URI("https://res.cloudinary.com/#{CLOUD}/image/upload/#{id}")
  Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.head(uri.path).is_a?(Net::HTTPSuccess) }
end
puts "\nVerified #{ids.size - broken.size}/#{ids.size} images."
broken.each { |u| warn "  BROKEN: #{u}" }
exit(broken.empty? ? 0 : 1)
