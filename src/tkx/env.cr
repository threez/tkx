require "./errors"

module Tkx
  # Locating the ".tickets" directory: an explicit TICKETS_DIR env var wins
  # outright; otherwise walk up from the current directory (inclusive of
  # "/") looking for an existing ".tickets" folder.
  class Env
    WRITE_COMMANDS = {"create", "tui"}

    def initialize(@cmd : String)
    end

    # Resolves TICKETS_DIR for a built-in command, raising CliError on
    # failure. Write commands (currently just "create") may initialize a
    # fresh ".tickets" in the current directory when none was found.
    def init_tickets_dir : String
      is_write = WRITE_COMMANDS.includes?(@cmd)

      if dir = find_tickets_dir
        if !is_write && !Dir.exists?(dir)
          raise CliError.new("Error: tickets directory '#{dir}' does not exist")
        end
        return dir
      end

      return ".tickets" if is_write

      raise CliError.new(
        "Error: no .tickets directory found (searched parent directories)\n" \
        "Run 'tk create' to initialize, or set TICKETS_DIR env var"
      )
    end

    private def find_tickets_dir : String?
      if (v = ENV["TICKETS_DIR"]?) && !v.empty?
        return v
      end

      dir = Dir.current
      loop do
        candidate = File.join(dir, ".tickets")
        return candidate if Dir.exists?(candidate)

        parent = File.dirname(dir)
        break if parent == dir
        dir = parent
      end

      nil
    end
  end
end
