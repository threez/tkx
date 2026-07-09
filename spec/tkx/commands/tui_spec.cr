require "../../spec_helper"

# The TUI takes over the terminal in raw mode, so it can't be driven through
# TkxSpec.run (no real tty in the test harness). This only checks the piece
# of "tui" behavior that doesn't require a screen: that it's treated as a
# write command, falling back to ".tickets" in the current directory instead
# of erroring when none exists yet -- same as "create".
describe "tkx tui" do
  it "is registered as a write command so it initializes .tickets when missing" do
    Tkx::Env::WRITE_COMMANDS.includes?("tui").should be_true
  end
end
