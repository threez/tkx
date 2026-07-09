require "json"
require "./command"

module Tkx
  module Commands
    # Implements the "query" command: dumps every ticket's frontmatter as one
    # JSON object per line. Unlike the original, this needs no external `jq`
    # dependency for plain output -- Crystal's own JSON builder handles that.
    # `jq` is only shelled out to when an optional filter expression is given.
    class Query < Command
      @[Register(name: "query", usage: "query [jq-filter]", summary: "Output tickets as JSON, optionally filtered with jq")]
      def run : Int32
        lines = @repository.all.compact_map { |ticket| to_json_line(ticket) }

        filter = @args.first?
        if filter && !filter.empty?
          run_jq_filter(lines, filter)
        else
          lines.each { |line| puts line }
          0
        end
      end

      private def to_json_line(ticket : Ticket) : String?
        fields = ticket.raw_fields
        return nil if fields.empty?

        JSON.build do |json|
          json.object do
            fields.each do |key, value|
              json.field(key) do
                if array_value?(value)
                  json.array { Ticket.parse_array(value).each { |item| json.string(item) } }
                else
                  json.string(value)
                end
              end
            end
          end
        end
      end

      private def array_value?(value : String) : Bool
        value.starts_with?('[') && value.ends_with?(']')
      end

      private def run_jq_filter(lines : Array(String), filter : String) : Int32
        input = lines.map { |line| line + "\n" }.join

        process = Process.new("jq", ["-c", "select(#{filter})"],
          input: Process::Redirect::Pipe,
          output: Process::Redirect::Inherit,
          error: Process::Redirect::Inherit)
        process.input.print input
        process.input.close
        process.wait.success? ? 0 : 1
      rescue File::NotFoundError
        STDERR.puts "Error: jq is required to use a query filter"
        1
      end
    end
  end
end
