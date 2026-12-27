# frozen_string_literal: true

# Runs examples/check.rb with the installed gem. A stand-in for the PDP on this machine answers, so
# this needs no account. The user alice may read documents, but not report-7.

require 'json'
require 'open3'
require 'socket'

# Answers each check of the example, and refuses every other request.
module StandIn
  module_function

  def serve(socket)
    target, headers = head(socket)
    body = JSON.parse(socket.read(headers.fetch('content-length').to_i))
    status = target.start_with?('POST /allowed ') ? 200 : 404
    status = 401 unless headers['authorization'] == 'Bearer example'
    reply = JSON.generate(allow: body.fetch('resource')['key'].nil?)
    socket.write("HTTP/1.1 #{status} Answer\r\nConnection: close\r\n" \
                 "Content-Length: #{reply.bytesize}\r\n\r\n#{reply}")
  ensure
    socket.close
  end

  def head(socket)
    target = socket.gets
    lines = Enumerator.produce { socket.gets.chomp }.take_while { |line| !line.empty? }
    [target, lines.to_h { |line| line.split(': ', 2) }.transform_keys(&:downcase)]
  end
end

server = TCPServer.new('127.0.0.1', 0)
Thread.new { loop { StandIn.serve(server.accept) } }
env = { 'PERMIT_API_KEY' => 'example', 'PERMIT_PDP_URL' => "http://127.0.0.1:#{server.addr[1]}" }
example = File.expand_path('../../examples/check.rb', __dir__)
output, errors, status = Open3.capture3(env, RbConfig.ruby, '-w', example)

expected = <<~TEXT
  alice may read documents: true
  alice may read report-7: false
  Without a PDP: false
TEXT
# The last check of the example has no PDP, and prints why.
unless status.success? && output == expected && errors.match?(/\ANo access, because .*\n\z/)
  abort "examples/check.rb printed:\n#{output}#{errors}"
end

puts "#{Gem::Specification.find_by_name('permit-sdk').full_gem_path} works on Ruby #{RUBY_VERSION}"
