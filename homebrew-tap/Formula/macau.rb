class Macau < Formula
  desc "macOS-native scripting engine with 230+ built-in functions"
  homepage "https://github.com/AdrianSimionov/macau"
  version "0.1.0-rc.2"
  license "MIT"

  on_arm do
    url "https://github.com/AdrianSimionov/macau/releases/download/v0.1.0-rc.2/macau-arm64"
    sha256 "54d231213fc41795a25c51e3fd211a804998c0e0500a9be6bf2d22f6a2e078ff"
  end

  on_intel do
    url "https://github.com/AdrianSimionov/macau/releases/download/v0.1.0-rc.2/macau-x86_64"
    sha256 "2ff4d391c9600964e952db4568bd1f76c259f48eda91b9824bfa5de543cf60ef"
  end

  depends_on :macos

  def install
    if Hardware::CPU.arm?
      bin.install "macau-arm64" => "macau"
    else
      bin.install "macau-x86_64" => "macau"
    end
  end

  test do
    (testpath/"test.mcs").write <<~EOS
      ConsoleWrite("Hello from macau!" & @CRLF)
    EOS
    assert_match "Hello from macau!", shell_output("#{bin}/macau test.mcs")
  end
end
