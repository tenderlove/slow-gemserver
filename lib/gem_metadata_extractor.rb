require 'rubygems'
require 'rubygems/package'
require 'zlib'
require 'stringio'
require 'digest'

class GemMetadataExtractor
  # Extract metadata from a .gem file
  # Returns a Gem::Specification object
  def self.extract(gem_path)
    File.open(gem_path, 'rb') do |file|
      Gem::Package::TarReader.new(file) do |tar|
        tar.each do |entry|
          if entry.full_name == 'metadata.gz'
            gzipped_data = entry.read
            yaml_data = Zlib::GzipReader.new(StringIO.new(gzipped_data)).read
            return Gem::Specification.from_yaml(yaml_data)
          end
        end
      end
    end
    raise "No metadata.gz found in #{gem_path}"
  end

  # Extract key information needed for compact index
  def self.extract_info(gem_path)
    spec = extract(gem_path)
    {
      name: spec.name,
      version: spec.version.to_s,
      platform: spec.platform.to_s,
      dependencies: extract_dependencies(spec),
      checksum: calculate_checksum(gem_path),
      required_ruby_version: spec.required_ruby_version.to_s,
      required_rubygems_version: spec.required_rubygems_version.to_s
    }
  end

  private

  def self.extract_dependencies(spec)
    # Only runtime dependencies for compact index
    spec.dependencies.select { |dep| dep.type == :runtime }.map do |dep|
      {
        name: dep.name,
        requirements: dep.requirement.requirements.map do |op, version|
          "#{op} #{version}"
        end
      }
    end
  end

  def self.calculate_checksum(gem_path)
    Digest::SHA256.file(gem_path).hexdigest
  end
end
