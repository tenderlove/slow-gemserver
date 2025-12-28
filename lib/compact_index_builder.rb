require 'digest'
require 'fileutils'
require_relative 'gem_metadata_extractor'

class CompactIndexBuilder
  def initialize(gems_dir, output_dir)
    @gems_dir = gems_dir
    @output_dir = output_dir
    @gems_metadata = {}
  end

  # Scan all gems and build index files
  def build
    scan_gems
    generate_versions_file
    generate_info_files
  end

  private

  def scan_gems
    Dir.glob(File.join(@gems_dir, '*.gem')).each do |gem_path|
      info = GemMetadataExtractor.extract_info(gem_path)
      @gems_metadata[info[:name]] ||= []
      @gems_metadata[info[:name]] << info
    end
  end

  # Generate /versions file
  def generate_versions_file
    lines = []
    lines << "created_at: #{Time.now.utc.strftime('%Y-%m-%dT%H:%M:%S.%LZ')}"
    lines << "---"

    @gems_metadata.keys.sort.each do |gem_name|
      versions = @gems_metadata[gem_name]

      # Format: gem_name version1,version2,version3 md5_of_info_file
      version_list = versions.map do |v|
        platform_suffix = (v[:platform] == 'ruby') ? '' : "-#{v[:platform]}"
        "#{v[:version]}#{platform_suffix}"
      end.join(',')

      # Calculate MD5 of the info file content
      info_content = generate_info_content(gem_name)
      md5 = Digest::MD5.hexdigest(info_content)

      lines << "#{gem_name} #{version_list} #{md5}"
    end

    File.write(File.join(@output_dir, 'versions'), lines.join("\n"))
  end

  # Generate /info/{gem_name} files
  def generate_info_files
    info_dir = File.join(@output_dir, 'info')
    FileUtils.mkdir_p(info_dir) unless Dir.exist?(info_dir)

    @gems_metadata.each do |gem_name, versions|
      content = generate_info_content(gem_name)
      File.write(File.join(info_dir, gem_name), content)
    end
  end

  def generate_info_content(gem_name)
    lines = []
    lines << "---"

    versions = @gems_metadata[gem_name]
    versions.each do |version_info|
      line_parts = []

      # Version with optional platform
      version_str = version_info[:version]
      version_str += "-#{version_info[:platform]}" unless version_info[:platform] == 'ruby'
      version_str += " "
      line_parts << version_str

      # Dependencies (optional, before pipe)
      deps = format_dependencies(version_info[:dependencies])
      line_parts << deps if deps && !deps.empty?

      # Requirements (after pipe)
      requirements = []
      requirements << "checksum:#{version_info[:checksum]}"

      # Add ruby requirement if specified
      if version_info[:required_ruby_version] &&
         version_info[:required_ruby_version] != '>= 0'
        ruby_req = normalize_requirement(version_info[:required_ruby_version])
        requirements << "ruby:#{ruby_req}"
      end

      # Add rubygems requirement if specified
      if version_info[:required_rubygems_version] &&
         version_info[:required_rubygems_version] != '>= 0'
        rubygems_req = normalize_requirement(version_info[:required_rubygems_version])
        requirements << "rubygems:#{rubygems_req}"
      end

      line = line_parts.join(' ')
      line += "|#{requirements.join(',')}"

      lines << line
    end

    lines.join("\n") + "\n"
  end

  def format_dependencies(dependencies)
    return nil if dependencies.empty?

    dependencies.map do |dep|
      # Format: gem_name:requirement&requirement
      constraints = dep[:requirements].join('&')
      "#{dep[:name]}:#{constraints}"
    end.join(',')
  end

  def normalize_requirement(req_string)
    # Convert "~> 3.0, >= 3.0.0" to "~> 3.0&>= 3.0.0"
    req_string.split(',').map(&:strip).join('&')
  end
end
