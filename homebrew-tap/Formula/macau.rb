class Macau < Formula
  desc "macOS-native scripting engine with 230+ built-in functions"
  homepage "https://github.com/AdrianSimionov/macau"
  version "0.1.0-rc.1"
  license "MIT"

  on_arm do
    url "https://github.com/AdrianSimionov/macau/releases/download/v0.1.0-rc.1/macau-arm64"
    sha256 "7ffa6b8cb464994a93ce28a6cf8855553ed200ed9de58fa25d3c74b67cb15258"
  end

  on_intel do
    url "https://github.com/AdrianSimionov/macau/releases/download/v0.1.0-rc.1/macau-x86_64"
    sha256 "3031361177b46e623b57279cda72ad521dfc722fa01539e8d7625c260d34e284"
  end

  depends_on :macos

  def install
    bin.install "macau"
  end

  test do
    (testpath/"test.mcs").write <<~EOS
      ConsoleWrite("Hello from macau!" & @CRLF)
    EOS
    assert_match "Hello from macau!", shell_output("#{bin}/macau test.mcs")
  end
end
