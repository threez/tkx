require "./tkx/errors"
require "./tkx/format"
require "./tkx/ticket"
require "./tkx/dependency_graph"
require "./tkx/ticket_repository"
require "./tkx/adapters/filesystem/ticket_repository"
require "./tkx/env"
require "./tkx/git_user"
require "./tkx/cli"

module Tkx
  VERSION = "0.2.0"

  def self.program_name : String
    File.basename(PROGRAM_NAME)
  end
end
