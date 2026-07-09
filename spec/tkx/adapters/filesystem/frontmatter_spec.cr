require "../../../spec_helper"

describe Tkx::Adapters::Filesystem::Frontmatter do
  describe "#get" do
    it "returns the value of a field, stripping only the leading space after the colon" do
      content = "---\nid: abc-1234\nstatus: open\n---\n# Title\n"
      Tkx::Adapters::Filesystem::Frontmatter.new(content).get("status").should eq("open")
    end

    it "returns nil when the field is absent" do
      content = "---\nid: abc-1234\n---\n# Title\n"
      Tkx::Adapters::Filesystem::Frontmatter.new(content).get("status").should be_nil
    end

    it "finds the field even when it isn't the first frontmatter line" do
      content = "---\nid: abc-1234\nstatus: open\ndeps: []\nlinks: []\npriority: 2\n---\n# Title\n"
      Tkx::Adapters::Filesystem::Frontmatter.new(content).get("priority").should eq("2")
    end

    it "matches on an exact 'field:' prefix, not just a leading-substring of the field name" do
      # "id:" is not a prefix of "identity:", so looking up "id" must not
      # accidentally pick up an unrelated "identity:" line.
      content = "---\nidentity: not-the-id-field\nid: abc-1234\n---\n# Title\n"
      Tkx::Adapters::Filesystem::Frontmatter.new(content).get("id").should eq("abc-1234")
    end

    it "does not match a field name that is only a prefix of a longer key" do
      # Looking up "id" should not match a hypothetical "ids:" line either.
      content = "---\nids: [x, y]\n---\n# Title\n"
      Tkx::Adapters::Filesystem::Frontmatter.new(content).get("id").should be_nil
    end
  end

  describe "#set" do
    it "replaces an existing field's line in place, preserving surrounding lines and order" do
      content = "---\nid: abc-1234\nstatus: open\ndeps: []\n---\n# Title\n\nBody text\n"
      updated = Tkx::Adapters::Filesystem::Frontmatter.new(content).set("status", "closed")

      updated.should eq("---\nid: abc-1234\nstatus: closed\ndeps: []\n---\n# Title\n\nBody text\n")
    end

    it "inserts 'field: value' immediately after the opening '---' when the field is missing" do
      content = "---\nid: abc-1234\nstatus: open\n---\n# Title\n"
      updated = Tkx::Adapters::Filesystem::Frontmatter.new(content).set("priority", "1")

      updated.should eq("---\npriority: 1\nid: abc-1234\nstatus: open\n---\n# Title\n")
    end

    it "is a no-op when there is no '---' delimiter at all" do
      content = "# Title\n\nJust a body, no frontmatter.\n"
      Tkx::Adapters::Filesystem::Frontmatter.new(content).set("status", "closed").should eq(content)
    end

    it "only rewrites the matched line's value, not the whole line's trailing content" do
      content = "---\nstatus: open  \n---\n# Title\n"
      updated = Tkx::Adapters::Filesystem::Frontmatter.new(content).set("status", "closed")
      updated.should eq("---\nstatus: closed\n---\n# Title\n")
    end
  end

  describe ".render" do
    it "builds the frontmatter block with just the required fields" do
      opts = Tkx::Ticket::Options.new
      block = Tkx::Adapters::Filesystem::Frontmatter.render("abc-1234", "2024-01-01T00:00:00Z", opts)

      block.should eq(<<-BLOCK.chomp)
        ---
        id: abc-1234
        status: open
        deps: []
        links: []
        created: 2024-01-01T00:00:00Z
        type: task
        priority: 2
        ---
        BLOCK
    end

    it "omits assignee/external-ref/parent/tags lines when those fields are empty" do
      opts = Tkx::Ticket::Options.new
      block = Tkx::Adapters::Filesystem::Frontmatter.render("abc-1234", "2024-01-01T00:00:00Z", opts)

      block.should_not contain("assignee:")
      block.should_not contain("external-ref:")
      block.should_not contain("parent:")
      block.should_not contain("tags:")
    end

    it "includes assignee/external-ref/parent when set" do
      opts = Tkx::Ticket::Options.new
      opts.assignee = "Jane Doe"
      opts.external_ref = "JIRA-123"
      opts.parent = "parent-001"
      block = Tkx::Adapters::Filesystem::Frontmatter.render("abc-1234", "2024-01-01T00:00:00Z", opts)

      block.should contain("assignee: Jane Doe")
      block.should contain("external-ref: JIRA-123")
      block.should contain("parent: parent-001")
    end

    it "renders tags as a bracketed, comma-space separated list" do
      opts = Tkx::Ticket::Options.new
      opts.tags = "ui,backend,urgent"
      block = Tkx::Adapters::Filesystem::Frontmatter.render("abc-1234", "2024-01-01T00:00:00Z", opts)

      block.should contain("tags: [ui, backend, urgent]")
    end

    it "reflects the given type and priority" do
      opts = Tkx::Ticket::Options.new
      opts.issue_type = "bug"
      opts.priority = "0"
      block = Tkx::Adapters::Filesystem::Frontmatter.render("abc-1234", "2024-01-01T00:00:00Z", opts)

      block.should contain("type: bug")
      block.should contain("priority: 0")
    end
  end
end
