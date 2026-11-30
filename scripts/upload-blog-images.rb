#!/usr/bin/env ruby
# frozen_string_literal: true

# upload-blog-images.rb — upload a new post's images to Cloudinary under
# explicit public IDs, so the post can reference them before (or while) they
# are uploaded. Ported from euroteamoutreach.org's script of the same name.
#
# A post's images are listed in scripts/blog-images/<post-slug>.tsv, one per
# line, tab-separated: type, public ID, source. The file stays in the repo as
# the record of where each image came from.
#
#   image	OFReport/2026-12-01-not-forgotten/field-road	~/Pictures/UGO/IMG_4322.jpg
#
# Public IDs go under OFReport/<post-slug>/ with descriptive names. A source is
# a local file or a URL that Cloudinary fetches itself. Blank lines and lines
# starting with # are ignored.
#
# Uploads go through the signed Upload API with explicit public IDs, because
# console uploads add a random suffix (…_ke0gf4) that a post cannot predict.
# overwrite=false makes a re-run safe: an ID that already exists is left as it
# is, so an interrupted run can simply be run again.
#
# Credentials come from CLOUDINARY_API_KEY and CLOUDINARY_API_SECRET in the
# environment and are never written to disk. Keep 1Password references to them
# (op://<vault>/<item>/<field>) in an env file outside the repo and run through
# `op run`, which hands the secret to this one process:
#
#   op run --env-file <secrets file> -- \
#     ruby scripts/upload-blog-images.rb --manifest scripts/blog-images/<post>.tsv
#   ruby scripts/upload-blog-images.rb --manifest scripts/blog-images/<post>.tsv --verify
#
# --verify checks that every ID delivers and needs no credentials. The key
# needs the Master Admin role; Media Library User and Viewer cannot upload.
#
# Ruby stdlib only.

require "digest"
require "net/http"
require "optparse"
require "uri"

CLOUD_BASE = File.read(File.expand_path("../hugo.toml", __dir__))[/cloudinaryBase\s*=\s*"([^"]+)"/, 1]
CLOUD = CLOUD_BASE.split("/").last

def load_rows(manifest)
  abort "No manifest at #{manifest}" unless File.exist?(manifest)
  File.readlines(manifest, chomp: true)
      .reject { |line| line.strip.empty? || line.start_with?("#") }
      .map { |line| line.split("\t", 3) }
end

def credentials
  key = ENV.fetch("CLOUDINARY_API_KEY") { abort "CLOUDINARY_API_KEY is not set (run through op run)" }
  secret = ENV.fetch("CLOUDINARY_API_SECRET") { abort "CLOUDINARY_API_SECRET is not set (run through op run)" }
  { key: key, secret: secret }
end

# Signed upload over an open connection to api.cloudinary.com. The signature
# covers every param except file, api_key and the resource type, sorted by
# name (Cloudinary's signing rules). This account uses fixed folders, so the
# folder comes from the public ID itself; no asset_folder param.
def upload(http, type, public_id, source, creds)
  params = {
    "overwrite" => "false",
    "public_id" => public_id,
    "timestamp" => Time.now.to_i.to_s
  }
  to_sign = params.sort.map { |k, v| "#{k}=#{v}" }.join("&")
  params["signature"] = Digest::SHA1.hexdigest(to_sign + creds[:secret])
  params["api_key"] = creds[:key]

  req = Net::HTTP::Post.new("/v1_1/#{CLOUD}/#{type}/upload")
  file = source.start_with?("http") ? source : File.open(File.expand_path(source), "rb")
  req.set_form([["file", file], *params.to_a], "multipart/form-data")
  http.request(req)
ensure
  file.close if file.respond_to?(:close)
end

verify = false
manifest = nil
OptionParser.new do |o|
  o.banner = "Usage: #{$PROGRAM_NAME} --manifest scripts/blog-images/<post>.tsv [--verify]"
  o.on("--manifest PATH", "The post's image manifest (required)") { |p| manifest = File.expand_path(p) }
  o.on("--verify", "Check every public ID delivers from Cloudinary") { verify = true }
end.parse!
abort "--manifest is required" unless manifest

rows = load_rows(manifest)

if verify
  cdn = URI(CLOUD_BASE)
  missing = Net::HTTP.start(cdn.host, cdn.port, use_ssl: true) do |http|
    rows.reject do |type, id, _|
      ext = type == "video" ? ".mp4" : ""
      http.head("#{cdn.path}/#{type}/upload/#{id}#{ext}").is_a?(Net::HTTPSuccess)
    end
  end
  puts "#{rows.size - missing.size}/#{rows.size} deliver from Cloudinary"
  missing.each { |type, id, _| puts "  MISSING #{type} #{id}" }
  exit(missing.empty? ? 0 : 1)
end

creds = credentials
failures = 0
Net::HTTP.start("api.cloudinary.com", 443, use_ssl: true, read_timeout: 300) do |http|
  rows.each_with_index do |(type, id, source), i|
    res = upload(http, type, id, source, creds)
    if res.is_a?(Net::HTTPSuccess)
      status = res.body.include?('"existing":true') ? "exists" : "uploaded"
      puts format("%3d/%d  %-8s %s", i + 1, rows.size, status, id)
    else
      failures += 1
      puts format("%3d/%d  %-8s %s", i + 1, rows.size, "FAILED", id)
      puts "        #{res.code} #{res.body[0, 200]}"
    end
  end
end
puts failures.zero? ? "All #{rows.size} in place." : "#{failures} failed; fix and re-run (existing IDs are skipped)."
exit(failures.zero? ? 0 : 1)
