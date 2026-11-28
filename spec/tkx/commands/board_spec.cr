require "../../spec_helper"

describe "tkx board" do
  it "groups tickets into phase columns with counts and point totals" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "t-0001", "Alpha", status: "ready", estimate: 5)
      TkxSpec.create_ticket(dir, "t-0002", "Beta", status: "ready", estimate: 8)
      TkxSpec.create_ticket(dir, "t-0003", "Gamma", status: "review", estimate: 3)
      TkxSpec.create_ticket(dir, "t-0004", "Delta")

      result = TkxSpec.run("board", "--width", "130", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("BACKLOG (1 · 0 pts)")
      result.stdout.should contain("READY (2 · 13 pts)")
      result.stdout.should contain("REVIEW (1 · 3 pts)")
      result.stdout.should contain("DONE (0 · 0 pts)")
      result.stdout.should contain("t-0001 [5] Alpha")
      result.stdout.should contain("t-0004 [-] Delta")
    end
  end

  it "orders cards by rank within a column" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "t-0001", "First by id", status: "ready", estimate: 1, rank: 2)
      TkxSpec.create_ticket(dir, "t-0002", "Ranked first", status: "ready", estimate: 1, rank: 1)

      out = TkxSpec.run("board", "--width", "60", dir: dir).stdout
      out.index!("Ranked first").should be < out.index!("First by id")
    end
  end

  it "stacks the columns when the width is too narrow for side by side" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "t-0001", "Alpha")
      out = TkxSpec.run("board", "--width", "60", dir: dir).stdout
      out.lines.first.should eq("BACKLOG (1 · 0 pts)")
      out.should_not contain(" | ")
    end
  end

  it "prints all five phase headers even for an empty repository" do
    TkxSpec.in_tmp_dir do |dir|
      Dir.mkdir_p(TkxSpec.tickets_dir(dir))
      out = TkxSpec.run("board", "--width", "130", dir: dir).stdout
      %w[BACKLOG READY IN_PROGRESS REVIEW DONE].each { |label| out.should contain(label) }
    end
  end
end

describe Tkx::Board do
  it "counts unestimated tickets and sums points per column" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "t-0001", "A", estimate: 2)
      TkxSpec.create_ticket(dir, "t-0002", "B")
      repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))

      backlog = Tkx::Board.new(repo.all).column("open")
      backlog.try(&.points).should eq(2)
      backlog.try(&.unestimated).should eq(1)
    end
  end

  it "computes reorder targets" do
    Tkx::Board.target_index("top", 2, 4).should eq(0)
    Tkx::Board.target_index("bottom", 0, 4).should eq(3)
    Tkx::Board.target_index("up", 0, 4).should eq(0)
    Tkx::Board.target_index("down", 3, 4).should eq(3)
    Tkx::Board.target_index("2", 0, 4).should eq(1)
    Tkx::Board.target_index("9", 0, 4).should be_nil
    Tkx::Board.target_index("nope", 0, 4).should be_nil
  end
end
