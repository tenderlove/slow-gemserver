require "stringio"
require "zlib"
require "psych"
require "strscan"
require "rubygems/specification"
require "rubygems/package"
require "rake/clean"

def make_gem name, version, deps
  spec = Gem::Specification.new
  spec.name = name
  spec.version = version
  spec.summary = "a gem"
  spec.authors = ["an-author"]
  deps.each do |name, version|
    spec.add_dependency name, version
  end
  checksums = {
    "SHA256" => {},
    "SHA512" => {},
  }
  tar = StringIO.new(''.b)

  Gem::Package::TarWriter.new(tar) do |gem_tar|
    sha256 = OpenSSL::Digest.new "SHA256"
    sha512 = OpenSSL::Digest.new "SHA512"

    gem_tar.add_file "metadata.gz", 0o444 do |io|
      yaml = spec.to_yaml
      Gem::Package::DigestIO.wrap(io, [["SHA256", sha256], ["SHA512", sha512]]) do |dio|
        gz_io = Zlib::GzipWriter.new dio, Zlib::BEST_COMPRESSION
        gz_io.write yaml
        gz_io.close
      end
      checksums["SHA256"]["metadata.gz"] = sha256.hexdigest
      checksums["SHA512"]["metadata.gz"] = sha512.hexdigest
    end

    sha256 = OpenSSL::Digest.new "SHA256"
    sha512 = OpenSSL::Digest.new "SHA512"

    gem_tar.add_file "data.tar.gz", 0o444 do |io|
      Gem::Package::DigestIO.wrap(io, [["SHA256", sha256], ["SHA512", sha512]]) do |dio|
        gz_io = Zlib::GzipWriter.new dio, Zlib::BEST_COMPRESSION
        Gem::Package::TarWriter.new gz_io do |data_tar|
          data = "module #{name.upcase}; end"
          data_tar.add_file_simple "lib/#{name}.rb", 0o444, data.bytesize do |file_io|
            file_io.write data
          end
        end
        gz_io.close
      end
      checksums["SHA256"]["data.tar.gz"] = sha256.hexdigest
      checksums["SHA512"]["data.tar.gz"] = sha512.hexdigest
    end

    sha256 = OpenSSL::Digest.new "SHA256"
    sha512 = OpenSSL::Digest.new "SHA512"

    gem_tar.add_file "checksums.yaml.gz", 0o444 do |io|
      Gem::Package::DigestIO.wrap(io, [["SHA256", sha256], ["SHA512", sha512]]) do |dio|
        gz_io = Zlib::GzipWriter.new dio, Zlib::BEST_COMPRESSION
        gz_io.write Psych.dump(checksums)
        gz_io.close
      end
      checksums["SHA256"]["checksms.yaml.gz"] = sha256.hexdigest
      checksums["SHA512"]["checksms.yaml.gz"] = sha512.hexdigest
    end
  end

  tar.string
end

def parse gems
  tree = {}
  gems.split(";").each do |decl|
    src, dep = decl.strip.split("->").map(&:strip)
    tree[src] ||= []
    if dep
      tree[dep] ||= []
      tree[src] << dep
    end
  end

  tree
end

TREE = parse("a -> b; b -> c; d; e; f")

file "gems/" do |t|
  mkdir_p t.name
end

rule ".gem" => ["Rakefile", "gems/"] do |t|
  name, version = File.basename(t.name, ".gem").split("-")
  gem_data = make_gem(name, version, TREE[name].map { |n| [n, "1.0.0" ] })
  puts "Building #{t.name}"
  File.binwrite(t.name, gem_data)
end

gemfiles = TREE.keys.map { "gems/#{_1}-1.0.0.gem" }

task gems: gemfiles
task info: :gems do
  require_relative "lib/compact_index_builder"
  mkdir_p "data"
  cib = CompactIndexBuilder.new("gems", "data")
  cib.build
end

task :default => :info

task server: :info do
  require_relative 'lib/gem_server'

  # Configuration
  GEMS_DIR = File.join(__dir__, 'gems')
  DATA_DIR = File.join(__dir__, 'data')
  PORT = ENV['PORT'] || 9292
  DOWNLOAD_TIME = (ENV['DOWNLOAD_TIME'] || 3.0).to_f

  puts "Starting WEBrick server..."
  server = GemServer.new(
    gems_dir: GEMS_DIR,
    data_dir: DATA_DIR,
    port: PORT,
    download_time: DOWNLOAD_TIME
  )

  server.start
end

CLOBBER.include("gems")
CLOBBER.include("data")
