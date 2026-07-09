require "../../spec_helper"
require "json"

describe "tkx query" do
  it "outputs one JSON object per line for all tickets" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "query-001", "First ticket")
      TkxSpec.create_ticket(dir, "query-002", "Second ticket")

      result = TkxSpec.run("query", dir: dir)
      result.success?.should be_true

      lines = result.stdout.split('\n').reject(&.empty?)
      lines.size.should eq(2)
      lines.each { |line| JSON.parse(line) }
    end
  end

  it "includes at least id, status, deps, links, type, and priority on every object" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "query-001", "Full ticket")

      result = TkxSpec.run("query", dir: dir)
      parsed = JSON.parse(result.stdout).as_h

      %w[id status deps links type priority].each do |field|
        parsed.has_key?(field).should be_true
      end
    end
  end

  it "renders deps and links as real JSON arrays, not strings" do
    TkxSpec.in_tmp_dir do |dir|
      id_a = TkxSpec.run("create", "Depends on B", dir: dir).stdout
      id_b = TkxSpec.run("create", "Dependency", dir: dir).stdout
      TkxSpec.run("dep", id_a, id_b, dir: dir).success?.should be_true

      result = TkxSpec.run("query", dir: dir)
      by_id = result.stdout.split('\n').reject(&.empty?).map { |line| JSON.parse(line) }
        .index_by(&.["id"].as_s)

      deps = by_id[id_a]["deps"].as_a
      deps.map(&.as_s).should eq([id_b])
    end
  end

  it "prints nothing when there are no tickets to query" do
    TkxSpec.in_tmp_dir do |dir|
      Dir.mkdir_p(TkxSpec.tickets_dir(dir))
      result = TkxSpec.run("query", dir: dir)
      result.stdout.should eq("")
    end
  end

  it "filters tickets through a jq expression given as the first argument" do
    TkxSpec.in_tmp_dir do |dir|
      open_id = TkxSpec.run("create", "Open ticket", dir: dir).stdout
      closed_id = TkxSpec.run("create", "Closed ticket", dir: dir).stdout
      TkxSpec.run("close", closed_id, dir: dir).success?.should be_true

      result = TkxSpec.run("query", %(.status == "open"), dir: dir)
      result.success?.should be_true
      result.stdout.should contain(open_id)
      result.stdout.should_not contain(closed_id)
    end
  end

  it "normalizes a legacy 'done' status to 'closed' in raw JSON output" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "query-001", "Legacy status ticket", status: "done")

      result = TkxSpec.run("query", dir: dir)
      parsed = JSON.parse(result.stdout).as_h

      parsed["status"].as_s.should eq("closed")
    end
  end

  it "round-trips assignee and tags fields exactly" do
    TkxSpec.in_tmp_dir do |dir|
      id = TkxSpec.run("create", "Tagged ticket", "-a", "Jane", "--tags", "ui,backend", dir: dir).stdout

      result = TkxSpec.run("query", dir: dir)
      parsed = JSON.parse(result.stdout).as_h

      parsed["assignee"].as_s.should eq("Jane")
      parsed["tags"].as_a.map(&.as_s).should eq(["ui", "backend"])
      parsed["id"].as_s.should eq(id)
    end
  end
end
