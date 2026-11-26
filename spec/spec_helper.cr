require "spec"
require "../src/blurhash"

def fixture_path(*parts : String) : Path
  Path[__DIR__, "fixtures", *parts].expand
end

# Imagem sintética determinística 8x8: r = x*32, g = y*32, b = 128.
# O hash 4x3 foi gerado com a implementação de referência (woltapp/blurhash C).
def gradient_rgb(channels : Int32 = 3) : Bytes
  width = 8
  height = 8

  Bytes.new(width * height * channels) do |i|
    pixel = i // channels
    x = pixel % width
    y = pixel // width

    case i % channels
    when 0 then (x * 32).to_u8
    when 1 then (y * 32).to_u8
    else        128_u8
    end
  end
end
