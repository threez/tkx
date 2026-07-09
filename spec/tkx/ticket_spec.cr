require "../spec_helper"

private def plain_ticket(
  id = "abc-1234",
  status = "open",
  title = "Title",
  body = "",
  deps = [] of String,
  links = [] of String,
  priority = "2",
  assignee = "",
  tags = [] of String,
  parent = nil,
  external_ref = "",
  type = "task",
  notes = [] of Tkx::Ticket::Note,
  raw_fields = {} of String => String,
  created = "",
) : Tkx::Ticket
  Tkx::Ticket.new(
    id: id, status: status, title: title, body: body, deps: deps, links: links,
    priority: priority, assignee: assignee, tags: tags, parent: parent,
    external_ref: external_ref, type: type, notes: notes, raw_fields: raw_fields,
    created: created,
  )
end

describe Tkx::Ticket do
  describe "#priority_i" do
    it "returns the parsed integer for a normal priority value" do
      plain_ticket(priority: "4").priority_i.should eq(4)
    end

    it "returns the parsed integer for priority 0" do
      plain_ticket(priority: "0").priority_i.should eq(0)
    end

    it "falls back to 2 when priority is blank" do
      plain_ticket(priority: "").priority_i.should eq(2)
    end

    it "falls back to 2 when priority is non-numeric garbage" do
      plain_ticket(priority: "not-a-number").priority_i.should eq(2)
    end
  end

  describe "#has_tag?" do
    it "reports whether the tag is present" do
      ticket = plain_ticket(tags: ["ui", "backend"])
      ticket.has_tag?("ui").should be_true
      ticket.has_tag?("ops").should be_false
    end
  end

  describe "#add_dep / #remove_dep" do
    it "report whether anything changed" do
      ticket = plain_ticket

      ticket.add_dep("other-1").should be_true
      ticket.deps.should eq(["other-1"])
      ticket.add_dep("other-1").should be_false

      ticket.remove_dep("other-1").should be_true
      ticket.deps.should eq([] of String)
      ticket.remove_dep("other-1").should be_false
    end
  end

  describe "#add_link / #remove_link" do
    it "report whether anything changed" do
      ticket = plain_ticket

      ticket.add_link("other-1").should be_true
      ticket.links.should eq(["other-1"])
      ticket.add_link("other-1").should be_false

      ticket.remove_link("other-1").should be_true
      ticket.links.should eq([] of String)
      ticket.remove_link("other-1").should be_false
    end
  end

  describe "#add_note" do
    it "appends a structured, timestamped note" do
      ticket = plain_ticket
      ticket.add_note("First note", timestamp: "2024-01-01T00:00:00Z")

      ticket.notes.size.should eq(1)
      ticket.notes[0].timestamp.should eq("2024-01-01T00:00:00Z")
      ticket.notes[0].body.should eq("First note")
    end
  end

  describe ".normalize_status" do
    it "maps a legacy 'done' status to 'closed'" do
      Tkx::Ticket.normalize_status("done").should eq("closed")
    end

    it "passes through unknown statuses unchanged" do
      Tkx::Ticket.normalize_status("open").should eq("open")
    end
  end

  describe ".parse_array" do
    it "parses an empty array" do
      Tkx::Ticket.parse_array("[]").should eq([] of String)
    end

    it "parses a bracketed, comma-space separated list" do
      Tkx::Ticket.parse_array("[a, b, c]").should eq(["a", "b", "c"])
    end

    it "parses a bracketed list with no spaces after commas" do
      Tkx::Ticket.parse_array("[a,b,c]").should eq(["a", "b", "c"])
    end

    it "trims stray internal whitespace around each element" do
      Tkx::Ticket.parse_array("[ a ,  b ,c ]").should eq(["a", "b", "c"])
    end

    it "returns an empty array for nil input" do
      Tkx::Ticket.parse_array(nil).should eq([] of String)
    end

    it "returns an empty array for a raw string that isn't bracketed" do
      Tkx::Ticket.parse_array("").should eq([] of String)
    end

    it "degrades a nested single-element array into its bare value" do
      Tkx::Ticket.parse_array("[[ESTIMATE], partner]").should eq(["ESTIMATE", "partner"])
    end

    it "degrades a nested single-element array in the last position" do
      Tkx::Ticket.parse_array("[partner, [ESTIMATE]]").should eq(["partner", "ESTIMATE"])
    end
  end

  describe ".generate_id" do
    it "matches <prefix>-<4 lowercase alphanumeric chars>" do
      Tkx::Ticket.generate_id.should match(/^[a-z0-9]+-[a-z0-9]{4}$/)
    end

    it "derives a 2-letter prefix from a hyphenated directory name" do
      TkxSpec.in_tmp_dir do |dir|
        project_dir = File.join(dir, "my-project")
        Dir.mkdir_p(project_dir)
        Dir.cd(project_dir) do
          Tkx::Ticket.generate_id.should start_with("mp-")
        end
      end
    end

    it "falls back to the first 3 characters of the directory name when it has no separators" do
      TkxSpec.in_tmp_dir do |dir|
        project_dir = File.join(dir, "plan")
        Dir.mkdir_p(project_dir)
        Dir.cd(project_dir) do
          Tkx::Ticket.generate_id.should start_with("pla-")
        end
      end
    end
  end
end
