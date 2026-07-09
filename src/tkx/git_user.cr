module Tkx
  # Best-effort local git user name, used as the default assignee for a
  # newly created ticket -- both the CLI `create` command and the TUI's
  # "New Ticket" form default to this. Empty string if git isn't
  # configured, isn't installed, or isn't on PATH.
  module GitUser
    def self.name : String
      output = IO::Memory.new
      status = Process.run("git", ["config", "user.name"], output: output, error: Process::Redirect::Close)
      status.success? ? output.to_s.strip : ""
    rescue
      ""
    end
  end
end
