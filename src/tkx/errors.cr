module Tkx
  # A user-facing CLI failure: message goes to stderr, process exits with code.
  class CliError < Exception
    getter exit_code : Int32

    def initialize(message : String, @exit_code : Int32 = 1)
      super(message)
    end
  end

  # Domain-level errors raised by Repository/DependencyGraph. Plain
  # exceptions (no exit_code) so a library caller doesn't need to know
  # about CliError -- cli.cr translates these to CLI messages/exit codes
  # at the boundary.
  class TicketNotFound < Exception
    def initialize(id : String)
      super("Error: ticket '#{id}' not found")
    end
  end

  class AmbiguousTicketId < Exception
    def initialize(id : String)
      super("Error: ambiguous ID '#{id}' matches multiple tickets")
    end
  end
end
