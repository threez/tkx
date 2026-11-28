require "../../spec_helper"

describe "tkx dep" do
  describe "add" do
    it "adds a dependency and reports it" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Main task")
        TkxSpec.create_ticket(dir, "task-0002", "Dependency task")

        result = TkxSpec.run("dep", "task-0001", "task-0002", dir: dir)
        result.success?.should be_true
        result.stdout.should eq("Added dependency: task-0001 -> task-0002")
        TkxSpec.ticket_content(dir, "task-0001").should match(/^deps: \[task-0002\]/m)
      end
    end

    it "is idempotent (succeeds, does not duplicate)" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Main task")
        TkxSpec.create_ticket(dir, "task-0002", "Dependency task")
        TkxSpec.add_dep(dir, "task-0001", "task-0002")

        result = TkxSpec.run("dep", "task-0001", "task-0002", dir: dir)
        result.success?.should be_true
        result.stdout.should eq("Dependency already exists")
      end
    end

    it "fails with a clear error for a non-existent dependency id" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Main task")
        result = TkxSpec.run("dep", "task-0001", "nonexistent", dir: dir)
        result.success?.should be_false
        result.stderr.should contain("Error: ticket 'nonexistent' not found")
      end
    end

    it "fails with a clear error for a non-existent primary id" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0002", "Dependency task")
        result = TkxSpec.run("dep", "nonexistent", "task-0002", dir: dir)
        result.success?.should be_false
        result.stderr.should contain("Error: ticket 'nonexistent' not found")
      end
    end

    it "matches dependency ids exactly, not by substring" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-1", "One")
        TkxSpec.create_ticket(dir, "task-10", "Ten")

        result = TkxSpec.run("dep", "task-1", "task-10", dir: dir)
        result.success?.should be_true
        result.stdout.should eq("Added dependency: task-1 -> task-10")

        content = TkxSpec.ticket_content(dir, "task-1")
        content.should match(/^deps: \[task-10\]/m)
      end
    end
  end

  describe "undep" do
    it "removes an existing dependency" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Main task")
        TkxSpec.create_ticket(dir, "task-0002", "Dependency task")
        TkxSpec.add_dep(dir, "task-0001", "task-0002")

        result = TkxSpec.run("undep", "task-0001", "task-0002", dir: dir)
        result.success?.should be_true
        result.stdout.should eq("Removed dependency: task-0001 -/-> task-0002")
        TkxSpec.ticket_content(dir, "task-0001").should match(/^deps: \[\]/m)
      end
    end

    it "fails (but prints to stdout) when the dependency isn't present" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Main task")
        TkxSpec.create_ticket(dir, "task-0002", "Dependency task")

        result = TkxSpec.run("undep", "task-0001", "task-0002", dir: dir)
        result.success?.should be_false
        result.stdout.should eq("Dependency not found")
      end
    end

    it "removes exactly one element without corrupting substring-adjacent ids" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-1", "One")
        TkxSpec.create_ticket(dir, "task-10", "Ten")
        TkxSpec.create_ticket(dir, "task-100", "Hundred")
        TkxSpec.add_dep(dir, "task-1", "task-10")
        TkxSpec.add_dep(dir, "task-1", "task-100")

        result = TkxSpec.run("undep", "task-1", "task-10", dir: dir)
        result.success?.should be_true

        content = TkxSpec.ticket_content(dir, "task-1")
        content.should match(/^deps: \[task-100\]/m)
        content.should_not contain("task-10]")
      end
    end
  end

  describe "tree" do
    it "shows every ticket in a simple chain, with status and title" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Main task")
        TkxSpec.create_ticket(dir, "task-0002", "Dependency task")
        TkxSpec.create_ticket(dir, "task-0003", "Another task")
        TkxSpec.add_dep(dir, "task-0001", "task-0002")
        TkxSpec.add_dep(dir, "task-0002", "task-0003")

        result = TkxSpec.run("dep", "tree", "task-0001", dir: dir)
        result.success?.should be_true
        result.stdout.should contain("task-0001")
        result.stdout.should contain("task-0002")
        result.stdout.should contain("task-0003")
        result.stdout.should contain("[open]")
        result.stdout.should contain("Main task")
      end
    end

    it "uses box-drawing characters for the tree" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Main task")
        TkxSpec.create_ticket(dir, "task-0002", "Dependency task")
        TkxSpec.add_dep(dir, "task-0001", "task-0002")

        result = TkxSpec.run("dep", "tree", "task-0001", dir: dir)
        has_tree_chars = %w[├ └ │ ─].any? { |char| result.stdout.includes?(char) }
        has_tree_chars.should be_true
      end
    end

    it "handles a direct cycle without hanging or crashing" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Main task")
        TkxSpec.create_ticket(dir, "task-0002", "Dependency task")
        TkxSpec.add_dep(dir, "task-0001", "task-0002")
        TkxSpec.add_dep(dir, "task-0002", "task-0001")

        result = TkxSpec.run("dep", "tree", "task-0001", dir: dir)
        result.success?.should be_true
        result.stdout.should contain("task-0001")
        result.stdout.should contain("task-0002")
      end
    end

    it "renders a known multi-child tree exactly, byte for byte" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Root")
        TkxSpec.create_ticket(dir, "task-0002", "Child B shallow")
        TkxSpec.create_ticket(dir, "task-0003", "Child A shallow")
        TkxSpec.create_ticket(dir, "task-0004", "Child C deep")
        TkxSpec.create_ticket(dir, "task-0005", "Grandchild")
        TkxSpec.add_dep(dir, "task-0001", "task-0002")
        TkxSpec.add_dep(dir, "task-0001", "task-0003")
        TkxSpec.add_dep(dir, "task-0001", "task-0004")
        TkxSpec.add_dep(dir, "task-0004", "task-0005")

        result = TkxSpec.run("dep", "tree", "task-0001", dir: dir)
        result.stdout.should eq(<<-TREE.chomp
          task-0001 [open] Root
          ├── task-0002 [open] Child B shallow
          ├── task-0003 [open] Child A shallow
          └── task-0004 [open] Child C deep
              └── task-0005 [open] Grandchild
          TREE
        )
      end
    end

    it "sorts children by subtree depth then id, de-duplicating a shared descendant" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Root")
        TkxSpec.create_ticket(dir, "task-0010", "Shallow C")
        TkxSpec.create_ticket(dir, "task-0005", "Shallow A")
        TkxSpec.create_ticket(dir, "task-0008", "Shallow B")
        TkxSpec.create_ticket(dir, "task-0020", "Deep B")
        TkxSpec.create_ticket(dir, "task-0015", "Deep A")
        TkxSpec.create_ticket(dir, "task-0025", "Deepest")
        TkxSpec.add_dep(dir, "task-0001", "task-0010")
        TkxSpec.add_dep(dir, "task-0001", "task-0005")
        TkxSpec.add_dep(dir, "task-0001", "task-0008")
        TkxSpec.add_dep(dir, "task-0001", "task-0020")
        TkxSpec.add_dep(dir, "task-0001", "task-0015")
        TkxSpec.add_dep(dir, "task-0020", "task-0025")
        TkxSpec.add_dep(dir, "task-0015", "task-0025")

        result = TkxSpec.run("dep", "tree", "task-0001", dir: dir)
        result.success?.should be_true

        # Confirmed against the actual reference bash implementation for
        # this exact fixture: ascending (subtree depth, id); task-0025 is
        # a shared descendant of both 0015 and 0020 (same depth via
        # either), so it's de-duplicated under whichever sorts first.
        result.stdout.should eq(<<-TREE.chomp
          task-0001 [open] Root
          ├── task-0005 [open] Shallow A
          ├── task-0008 [open] Shallow B
          ├── task-0010 [open] Shallow C
          ├── task-0015 [open] Deep A
          │   └── task-0025 [open] Deepest
          └── task-0020 [open] Deep B
          TREE
        )
      end
    end

    it "--full shows every occurrence of a shared descendant, without de-duplication" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Root")
        TkxSpec.create_ticket(dir, "task-0002", "Child B shallow")
        TkxSpec.create_ticket(dir, "task-0003", "Child A shallow")
        TkxSpec.add_dep(dir, "task-0001", "task-0002")
        TkxSpec.add_dep(dir, "task-0001", "task-0003")
        TkxSpec.add_dep(dir, "task-0002", "task-0003")

        result = TkxSpec.run("dep", "tree", "--full", "task-0001", dir: dir)
        result.success?.should be_true
        # task-0003 is a dependency of both the root and task-0002, so in
        # --full mode it must appear twice.
        result.stdout.scan("task-0003").size.should eq(2)
      end
    end

    it "rejects a missing id argument" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Main task")
        result = TkxSpec.run("dep", "tree", dir: dir)
        result.success?.should be_false
      end
    end
  end

  describe "cycle" do
    it "reports no cycles when there are none" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Main task")
        TkxSpec.create_ticket(dir, "task-0002", "Dependency task")
        TkxSpec.add_dep(dir, "task-0001", "task-0002")

        result = TkxSpec.run("dep", "cycle", dir: dir)
        result.success?.should be_true
        result.stdout.should eq("No dependency cycles found")
      end
    end

    it "detects a real cycle among open tickets" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Main task")
        TkxSpec.create_ticket(dir, "task-0002", "Dependency task")
        TkxSpec.add_dep(dir, "task-0001", "task-0002")
        TkxSpec.add_dep(dir, "task-0002", "task-0001")

        result = TkxSpec.run("dep", "cycle", dir: dir)
        result.success?.should be_true
        result.stdout.should contain("Cycle 1:")
        result.stdout.should contain("task-0001")
        result.stdout.should contain("task-0002")
        result.stdout.should contain(" -> ")
      end
    end

    it "excludes closed tickets from cycle detection" do
      TkxSpec.in_tmp_dir do |dir|
        TkxSpec.create_ticket(dir, "task-0001", "Main task")
        TkxSpec.create_ticket(dir, "task-0002", "Dependency task")
        TkxSpec.add_dep(dir, "task-0001", "task-0002")
        TkxSpec.add_dep(dir, "task-0002", "task-0001")
        TkxSpec.set_status(dir, "task-0002", "closed")

        result = TkxSpec.run("dep", "cycle", dir: dir)
        result.success?.should be_true
        result.stdout.should eq("No dependency cycles found")
      end
    end
  end
end
