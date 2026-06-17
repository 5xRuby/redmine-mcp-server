# frozen_string_literal: true

module RedmineMcp
  # Rails-native MCP transport using ActionController::Live SSE.
  #
  # SSE streams are stored in a Hash keyed by session_id.
  # McpController#messages sets Thread.current[:mcp_session_id] before calling
  # server.handle_request, so send_message can route the JSON-RPC response to
  # the correct stream without any shared mutable state between requests.
  class RailsTransport < FastMcp::Transports::BaseTransport
    def initialize(server)
      super(server, logger: Rails.logger)
      @streams = {}
      @mutex   = Mutex.new
    end

    def start; end
    def stop;  end

    def register_stream(session_id, stream)
      @mutex.synchronize { @streams[session_id] = stream }
    end

    def unregister_stream(session_id)
      @mutex.synchronize { @streams.delete(session_id) }
    end

    def send_message(message)
      session_id = Thread.current[:mcp_session_id]
      return unless session_id

      stream = @mutex.synchronize { @streams[session_id] }
      return unless stream

      json = message.is_a?(String) ? message : JSON.generate(message)
      stream.write("data: #{json}\n\n")
    rescue Errno::EPIPE, IOError
      unregister_stream(session_id)
    end
  end
end
