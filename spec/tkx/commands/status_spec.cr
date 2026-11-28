require "../../spec_helper"

describe "tkx status/start/close/reopen" do
  describe "status" do
    it "sets status to in_progress" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
        result = TkxSpec.run("status", "test-0001", "in_progress", dir: dir)
        result.success?.should be_true
        result.stdout.should eq("Updated test-0001 -> in_progress")
        TkxSpec.ticket_content(dir, "test-0001").should match(/^status: in_progress$/m)
      end
    end

    it "sets status to closed" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
        result = TkxSpec.run("status", "test-0001", "closed", dir: dir)
        result.success?.should be_true
        result.stdout.should eq("Updated test-0001 -> closed")
      end
    end

    it "sets status to open" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "test-0001", "Test ticket", status: "closed")
        result = TkxSpec.run("status", "test-0001", "open", dir: dir)
        result.success?.should be_true
        result.stdout.should eq("Updated test-0001 -> open")
      end
    end

    it "rejects an invalid status value" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
        result = TkxSpec.run("status", "test-0001", "bogus", dir: dir)
        result.success?.should be_false
        result.stderr.should contain("Error: invalid status 'bogus'")
        result.stderr.should contain("open ready in_progress review closed")
      end
    end

    it "fails for a non-existent ticket id" do
      TkxSpec.in_tmp_dir do |dir|
        Dir.mkdir_p(TkxSpec.tickets_dir(dir))
        result = TkxSpec.run("status", "nonexistent", "open", dir: dir)
        result.success?.should be_false
        result.stderr.should contain("Error: ticket 'nonexistent' not found")
      end
    end

    it "resolves a partial id" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "test-9999", "Test ticket")
        result = TkxSpec.run("status", "9999", "in_progress", dir: dir)
        result.success?.should be_true
        TkxSpec.ticket_content(dir, "test-9999").should match(/^status: in_progress$/m)
      end
    end

    it "shows a usage error and the valid statuses when the status arg is missing" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
        result = TkxSpec.run("status", "test-0001", dir: dir)
        result.success?.should be_false
        result.stderr.should contain("Usage:")
        result.stderr.should contain("open ready in_progress review closed")
      end
    end
  end

  describe "start" do
    it "sets status to in_progress" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
        result = TkxSpec.run("start", "test-0001", dir: dir)
        result.success?.should be_true
        result.stdout.should eq("Updated test-0001 -> in_progress")
      end
    end

    it "requires an id argument" do
      TkxSpec.in_tmp_dir do |dir|
        Dir.mkdir_p(TkxSpec.tickets_dir(dir))
        result = TkxSpec.run("start", dir: dir)
        result.success?.should be_false
        result.stderr.should contain("Usage:")
      end
    end
  end

  describe "close" do
    it "sets status to closed" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
        result = TkxSpec.run("close", "test-0001", dir: dir)
        result.success?.should be_true
        result.stdout.should eq("Updated test-0001 -> closed")
      end
    end

    it "requires an id argument" do
      TkxSpec.in_tmp_dir do |dir|
        Dir.mkdir_p(TkxSpec.tickets_dir(dir))
        result = TkxSpec.run("close", dir: dir)
        result.success?.should be_false
        result.stderr.should contain("Usage:")
      end
    end
  end

  describe "reopen" do
    it "sets status to open" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "test-0001", "Test ticket", status: "closed")
        result = TkxSpec.run("reopen", "test-0001", dir: dir)
        result.success?.should be_true
        result.stdout.should eq("Updated test-0001 -> open")
      end
    end

    it "requires an id argument" do
      TkxSpec.in_tmp_dir do |dir|
        Dir.mkdir_p(TkxSpec.tickets_dir(dir))
        result = TkxSpec.run("reopen", dir: dir)
        result.success?.should be_false
        result.stderr.should contain("Usage:")
      end
    end
  end
end
