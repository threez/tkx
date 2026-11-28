require "../../spec_helper"

describe "tkx phase" do
  it "moves a ticket to a phase and reports the label" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
      result = TkxSpec.run("phase", "test-0001", "review", dir: dir)
      result.success?.should be_true
      result.stdout.should eq("Updated test-0001 -> review")
      TkxSpec.ticket_content(dir, "test-0001").should match(/^status: review$/m)
    end
  end

  it "stores 'done' as closed and 'backlog' as open" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
      TkxSpec.run("phase", "test-0001", "done", dir: dir).stdout.should eq("Updated test-0001 -> done")
      TkxSpec.ticket_content(dir, "test-0001").should match(/^status: closed$/m)

      TkxSpec.run("phase", "test-0001", "backlog", dir: dir).stdout.should eq("Updated test-0001 -> backlog")
      TkxSpec.ticket_content(dir, "test-0001").should match(/^status: open$/m)
    end
  end

  it "refuses to mark an unestimated ticket ready" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
      result = TkxSpec.run("phase", "test-0001", "ready", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("has no estimate")
      TkxSpec.ticket_content(dir, "test-0001").should match(/^status: open$/m)
    end
  end

  it "allows ready without an estimate when --force is given" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
      result = TkxSpec.run("phase", "test-0001", "ready", "--force", dir: dir)
      result.success?.should be_true
      TkxSpec.ticket_content(dir, "test-0001").should match(/^status: ready$/m)
    end
  end

  it "marks an estimated ticket ready" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket", estimate: 3)
      result = TkxSpec.run("phase", "test-0001", "ready", dir: dir)
      result.success?.should be_true
      result.stdout.should eq("Updated test-0001 -> ready")
    end
  end

  it "rejects an unknown phase" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
      result = TkxSpec.run("phase", "test-0001", "bogus", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("invalid phase 'bogus'")
      result.stderr.should contain("backlog ready in_progress review done")
    end
  end

  it "shows usage when the phase argument is missing" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
      result = TkxSpec.run("phase", "test-0001", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Usage:")
    end
  end
end
