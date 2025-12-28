#!/usr/bin/env ruby

require_relative 'lib/gem_metadata_extractor'
require_relative 'lib/compact_index_builder'
require_relative 'lib/gem_server'

# Configuration
GEMS_DIR = File.join(__dir__, 'gems')
DATA_DIR = File.join(__dir__, 'data')
PORT = ENV['PORT'] || 9292
CHUNK_SIZE = (ENV['CHUNK_SIZE'] || 4096).to_i
DOWNLOAD_TIME = (ENV['DOWNLOAD_TIME'] || 0.0).to_f

# Ensure directories exist
Dir.mkdir(DATA_DIR) unless Dir.exist?(DATA_DIR)

puts "=" * 60
puts "Ruby Gem Server Initialization"
puts "=" * 60

# Step 1: Build compact index from gem files
puts "\n[1/2] Building compact index from gem files..."
builder = CompactIndexBuilder.new(GEMS_DIR, DATA_DIR)
builder.build
puts "✓ Index files generated in #{DATA_DIR}"

# Step 2: Start WEBrick server
puts "\n[2/2] Starting WEBrick server..."
server = GemServer.new(
  gems_dir: GEMS_DIR,
  data_dir: DATA_DIR,
  port: PORT,
  chunk_size: CHUNK_SIZE,
  download_time: DOWNLOAD_TIME
)

server.start
