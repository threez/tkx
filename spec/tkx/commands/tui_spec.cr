require "../../spec_helper"

# The TUI takes over the terminal in raw mode, so it can't be driven through
# TkxSpec.run (no real tty in the test harness). This only checks the pieces
# of "tui" behavior that don't require a screen: that it's treated as a
# write command, falling back to ".tickets" in the current directory instead
# of erroring when none exists yet -- same as "create" -- and that a bad
# --refresh value is rejected before the terminal is ever touched.
describe "tkx tui" do
  it "is registered as a write command so it initializes .tickets when missing" do
    Tkx::Env::WRITE_COMMANDS.includes?("tui").should be_true
  end

  it "rejects a non-numeric --refresh" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("tui", "--refresh", "soon", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("--refresh needs a number of seconds")
    end
  end

  it "rejects a negative --refresh" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("tui", "--refresh=-1", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("--refresh needs a number of seconds")
    end
  end

  it "documents --refresh in `tkx help tui`" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.run("help", "tui", dir: dir).stdout.should contain("--refresh")
    end
  end
end
