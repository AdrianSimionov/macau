class Macau < Formula
  desc "macOS-native scripting engine with 230+ built-in functions"
  homepage "https://github.com/AdrianSimionov/macau"
  url "https://github.com/AdrianSimionov/macau/archive/refs/tags/v0.1.0.tar.gz"
  sha256 "PLACEHOLDER_SHA256"
  license "MIT"

  depends_on macos: :sequoia

  def install
    system "make"
    bin.install "macau"
  end

  test do
    (testpath/"test.mcs").write <<~EOS
      ConsoleWrite("Hello from macau!" & @CRLF)
    EOS
    assert_match "Hello from macau!", shell_output("#{bin}/macau test.mcs")
  end
end
