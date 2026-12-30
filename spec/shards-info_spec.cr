require "./spec_helper"

describe "shards.info" do
  headers = HTTP::Headers{"Host" => "localhost"}

  it "renders /" do
    get "/", headers

    response.status_code.should eq(200)
  end

  it "rejects requests for an unknown host" do
    get "/", HTTP::Headers{"Host" => "example.com"}

    response.status_code.should eq(403)
  end

  it "rejects cross-origin writes before routing" do
    post "/", HTTP::Headers{"Host" => "localhost", "Origin" => "https://example.com"}

    response.status_code.should eq(403)
  end

  it "renders repository" do
    get "/github/crystal-lang/crystal", headers

    response.status_code.should eq(200)
  end

  it "renders repository dependencies" do
    get "/github/mamantoha/crest", headers

    response.status_code.should eq(200)
    response.body.should contain("Dependencies (1)")
    response.body.should contain("crystal")
  end

  it "renders tag repositories" do
    get "/tags/shard", headers

    response.status_code.should eq(200)
    response.body.should contain("shard")
    response.body.should contain("crystal-lang")
    response.body.should contain("crystal")
  end

  it "renders dependent repositories" do
    get "/github/crystal-lang/crystal/dependents", headers

    response.status_code.should eq(200)
    response.body.should contain("mamantoha")
    response.body.should contain("crest")
  end

  it "sorts repositories by association counts" do
    %w[dependents dependencies forks].each do |sort|
      get "/repositories?sort=#{sort}", headers

      response.status_code.should eq(200)
    end
  end

  it "renders 404 if repository not found" do
    get "/github/undefined/undefined", headers

    response.status_code.should eq(404)
  end

  it "renders 404 for page numbers that are too large" do
    get "/repositories?page=509742457", headers

    response.status_code.should eq(404)
  end

  it "renders 403 for Admin Area" do
    get "/admin", headers

    response.status_code.should eq(403)
  end
end
