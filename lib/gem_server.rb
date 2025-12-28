require 'webrick'
require 'digest'

class GemServer
  def initialize(gems_dir:, data_dir:, port: 9292, chunk_size: 4096, download_time: 0.0)
    @gems_dir = gems_dir
    @data_dir = data_dir
    @port = port
    @chunk_size = chunk_size
    @download_time = download_time
    @server = nil
  end

  def start
    @server = WEBrick::HTTPServer.new(
      Port: @port,
      DocumentRoot: '/',
      Logger: WEBrick::Log.new($stdout, WEBrick::Log::INFO),
      AccessLog: [[
        $stdout,
        WEBrick::AccessLog::COMBINED_LOG_FORMAT
      ]]
    )

    setup_routes

    # Handle Ctrl+C gracefully
    trap('INT') { @server.shutdown }

    puts "Gem server starting on http://localhost:#{@port}"
    puts "Endpoints:"
    puts "  GET /versions"
    puts "  GET /info/{gem_name}"
    puts "  GET /gems/{filename}"
    puts ""
    if @download_time > 0
      puts "Slow streaming enabled:"
      puts "  Chunk size: #{@chunk_size} bytes"
      puts "  Fixed download time: #{@download_time} seconds per gem"
      puts ""
    end

    @server.start
  end

  private

  def setup_routes
    # Route: GET /versions
    @server.mount_proc '/versions' do |req, res|
      versions_file = File.join(@data_dir, 'versions')

      if File.exist?(versions_file)
        res.body = File.read(versions_file)
        res['Content-Type'] = 'text/plain; charset=utf-8'
        res['ETag'] = calculate_etag(versions_file)
        res.status = 200
      else
        res.status = 404
        res.body = "versions file not found"
      end
    end

    # Route: GET /info/{gem_name}
    @server.mount_proc '/info' do |req, res|
      gem_name = req.path.split('/').last
      info_file = File.join(@data_dir, 'info', gem_name)

      if File.exist?(info_file)
        res.body = File.read(info_file)
        res['Content-Type'] = 'text/plain; charset=utf-8'
        res['ETag'] = calculate_etag(info_file)
        res.status = 200
      else
        res.status = 404
        res.body = "Gem not found: #{gem_name}"
      end
    end

    # Route: GET /gems/{filename}
    @server.mount_proc '/gems' do |req, res|
      filename = req.path.split('/').last
      gem_file = File.join(@gems_dir, filename)

      if File.exist?(gem_file) && filename.end_with?('.gem')
        file_size = File.size(gem_file)

        res['Content-Type'] = 'application/octet-stream'
        res['Content-Disposition'] = "attachment; filename=\"#{filename}\""
        res['Content-Length'] = file_size.to_s
        res['ETag'] = calculate_etag(gem_file)
        res.status = 200

        # Stream the file in chunks with optional delay
        if @download_time > 0
          # Calculate delay per chunk to achieve target download time
          chunk_size = @chunk_size
          num_chunks = (file_size.to_f / chunk_size).ceil
          # We sleep before each chunk except the first, giving us (num_chunks - 1) sleeps
          # For a single chunk file, no delay is needed
          chunk_delay = num_chunks > 1 ? (@download_time / (num_chunks - 1).to_f) : 0

          res.body = proc { |output|
            File.open(gem_file, 'rb') do |file|
              chunk_index = 0
              while chunk = file.read(chunk_size)
                # Sleep before writing each chunk (except the first)
                if chunk_index > 0
                  sleep(chunk_delay)
                end

                output.write(chunk)
                output.flush if output.respond_to?(:flush)
                chunk_index += 1
              end
            end
          }
        else
          # Fast path: read entire file at once
          res.body = File.read(gem_file, mode: 'rb')
        end
      else
        res.status = 404
        res.body = "Gem file not found: #{filename}"
      end
    end

    # Root endpoint - helpful information
    @server.mount_proc '/' do |req, res|
      if req.path == '/'
        res.body = <<~HTML
          <html>
          <head><title>Ruby Gem Server</title></head>
          <body>
            <h1>Ruby Gem Server</h1>
            <p>Compact Index API Endpoints:</p>
            <ul>
              <li><a href="/versions">/versions</a> - List of all gems and versions</li>
              <li>/info/{gem_name} - Dependency information for a gem</li>
              <li>/gems/{filename} - Download gem files</li>
            </ul>
            <h2>Available Gems:</h2>
            <ul>
              #{list_available_gems}
            </ul>
          </body>
          </html>
        HTML
        res['Content-Type'] = 'text/html'
        res.status = 200
      else
        res.status = 404
      end
    end
  end

  def calculate_etag(file_path)
    stat = File.stat(file_path)
    # ETag based on file size and modification time
    Digest::MD5.hexdigest("#{stat.size}-#{stat.mtime.to_i}")
  end

  def list_available_gems
    Dir.glob(File.join(@gems_dir, '*.gem')).map do |gem_file|
      filename = File.basename(gem_file)
      "<li><a href='/gems/#{filename}'>#{filename}</a></li>"
    end.join("\n")
  end
end
