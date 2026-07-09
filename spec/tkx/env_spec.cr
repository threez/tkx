require "../spec_helper"

describe "tickets directory resolution" do
  it "finds tickets in the current directory" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
      result = TkxSpec.run("ls", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("test-0001")
    end
  end

  it "finds tickets by walking up from a subdirectory" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
      subdir = File.join(dir, "src", "components")
      Dir.mkdir_p(subdir)
      result = TkxSpec.run("ls", dir: subdir)
      result.success?.should be_true
      result.stdout.should contain("test-0001")
    end
  end

  it "finds tickets by walking up from a deeper subdirectory" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
      subdir = File.join(dir, "src", "components", "ui")
      Dir.mkdir_p(subdir)
      result = TkxSpec.run("ls", dir: subdir)
      result.success?.should be_true
      result.stdout.should contain("test-0001")
    end
  end

  it "create initializes .tickets in the current directory, not an ancestor" do
    TkxSpec.in_tmp_dir do |dir|
      subdir = File.join(dir, "new-project")
      Dir.mkdir_p(subdir)
      result = TkxSpec.run("create", "First ticket", dir: subdir)
      result.success?.should be_true
      Dir.exists?(TkxSpec.tickets_dir(subdir)).should be_true
      Dir.exists?(TkxSpec.tickets_dir(dir)).should be_false
    end
  end

  it "fails a read command when no .tickets directory exists anywhere up to root" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("ready", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("no .tickets directory found")
    end
  end

  it "fails show similarly when no .tickets directory exists" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("show", "nonexistent", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("no .tickets directory found")
    end
  end

  it "TICKETS_DIR env var overrides the ancestor walk" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "parent-0001", "Parent ticket")

      other_base = File.join(dir, "other-tickets-base")
      TkxSpec.create_ticket(other_base, "other-0001", "Other ticket")

      subdir = File.join(dir, "src")
      Dir.mkdir_p(subdir)

      result = TkxSpec.run("ls", dir: subdir, env: {"TICKETS_DIR" => TkxSpec.tickets_dir(other_base)})
      result.success?.should be_true
      result.stdout.should contain("other-0001")
      result.stdout.should_not contain("parent-0001")
    end
  end

  it "help works even without any .tickets directory" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("help", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("minimal ticket system")
    end
  end

  it "help <command> shows that command's usage, summary, and flags" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("help", "create", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("Usage: tkx create [title] [options]")
      result.stdout.should contain("Create ticket, prints ID")
      result.stdout.should contain("-d, --description")
      result.stdout.should contain("Description text")
    end
  end

  it "help <command> works even without any .tickets directory" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("help", "mine", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("Usage: tkx mine")
      result.stdout.should contain("--active")
    end
  end

  it "help <command> shows just usage/summary for a command with no flags" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("help", "show", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("Usage: tkx show <id>")
      result.stdout.should contain("Display ticket")
    end
  end

  it "help <unknown-command> errors and falls back to the general listing" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("help", "bogus-command", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Unknown command: bogus-command")
      result.stdout.should contain("minimal ticket system")
    end
  end
end
