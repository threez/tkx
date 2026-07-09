require "../../spec_helper"

describe "tkx edit" do
  it "prints the file path instead of opening an editor when non-interactive" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "edit-0001", "Editable ticket")

      result = TkxSpec.run("edit", "edit-0001", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("Edit ticket file:")
      result.stdout.should contain(TkxSpec.ticket_path(dir, "edit-0001"))
    end
  end

  it "fails with a clear error for a non-existent ticket" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "edit-0001", "Editable ticket")

      result = TkxSpec.run("edit", "nonexistent", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Error: ticket 'nonexistent' not found")
    end
  end

  it "resolves a partial id" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "edit-0001", "Editable ticket")

      result = TkxSpec.run("edit", "0001", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("edit-0001.md")
    end
  end
end
