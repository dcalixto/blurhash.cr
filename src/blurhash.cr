require "stumpy_png"
require "./blurhash/*"

module Blurhash
  extend self

  alias RGB = {Float64, Float64, Float64}

  # Fonte de pixels usada no cálculo dos componentes.
  #
  # O algoritmo não precisa saber de onde os pixels vieram: PNG decodificado
  # pelo `stumpy_png`, buffer RGB vindo do ffmpeg/libvips, etc.
  module Source
    abstract def width : Int32
    abstract def height : Int32
    abstract def rgb(x : Int32, y : Int32) : {UInt8, UInt8, UInt8}
  end

  # Adapta um canvas do `stumpy_png` (PNG).
  struct CanvasSource
    include Source

    def initialize(@canvas : StumpyCore::Canvas)
    end

    def width : Int32
      @canvas.width
    end

    def height : Int32
      @canvas.height
    end

    def rgb(x : Int32, y : Int32) : {UInt8, UInt8, UInt8}
      @canvas[x, y].to_rgb8
    end
  end

  # Adapta um buffer cru de 8 bits por canal, linha a linha.
  #
  # `channels` 3 = RGB e 4 = RGBA (alpha ignorado). É a porta de entrada para
  # formatos que este shard não decodifica (JPEG, WebP, vídeo): decodifique com
  # a ferramenta que o projeto já tem e passe os bytes — nenhum decoder extra é
  # puxado como dependência.
  struct PixelSource
    include Source

    def initialize(@pixels : Bytes, @width : Int32, @height : Int32, @channels : Int32)
      raise ArgumentError.new("Width and height must be positive") unless @width > 0 && @height > 0
      raise ArgumentError.new("Channels must be 3 (RGB) or 4 (RGBA)") unless @channels.in?(3, 4)

      expected = @width.to_i64 * @height * @channels
      unless @pixels.size == expected
        raise ArgumentError.new(
          "Expected #{expected} bytes for #{@width}x#{@height} with #{@channels} channels, got #{@pixels.size}"
        )
      end
    end

    def width : Int32
      @width
    end

    def height : Int32
      @height
    end

    def rgb(x : Int32, y : Int32) : {UInt8, UInt8, UInt8}
      index = (y.to_i64 * @width + x) * @channels
      {@pixels[index], @pixels[index + 1], @pixels[index + 2]}
    end
  end

  # Returns components as `{x, y}` tuple for valid strings, `nil` otherwise.
  def components(str : String) : {Int32, Int32}?
    return if str.empty?

    size_flag = Base83.decode(str[0..0]).to_i

    x_components = (size_flag % 9) + 1
    y_components = (size_flag // 9) + 1

    expected_size = 4 + 2 * x_components * y_components
    return unless str.size == expected_size

    {x_components, y_components}
  end

  # NOTE: apenas PNG. Para JPEG/WebP/vídeo decodifique antes e use
  # `encode(x, y, pixels, width, height, channels)`.
  def encode(x_components : Int, y_components : Int, path : Path) : String
    case ext = path.extension.lstrip('.').downcase.presence
    when "png"
      encode(x_components, y_components, StumpyPNG.read(path.to_s))
    when nil
      raise ArgumentError.new "Missing file extension"
    else
      raise ArgumentError.new "Extension #{ext.inspect} is not supported (PNG only; pass decoded pixels for other formats)"
    end
  end

  def encode(x_components : Int, y_components : Int, canvas : StumpyCore::Canvas) : String
    encode(x_components, y_components, CanvasSource.new(canvas))
  end

  # `pixels` é RGB (3 canais) ou RGBA (4, alpha ignorado), 8 bits por canal,
  # linha a linha, com `width * height * channels` bytes.
  def encode(
    x_components : Int,
    y_components : Int,
    pixels : Bytes,
    width : Int32,
    height : Int32,
    channels : Int32 = 3,
  ) : String
    encode(x_components, y_components, PixelSource.new(pixels, width, height, channels))
  end

  def encode(x_components : Int, y_components : Int, source : Source) : String
    unless x_components.in?(1..8) && y_components.in?(1..8)
      raise ArgumentError.new "Component counts must be between 1 and 8"
    end

    width = source.width
    height = source.height

    # no pixels, no fun
    return "" unless width > 0 && height > 0

    factors = [] of RGB

    (0...y_components).each do |y|
      (0...x_components).each do |x|
        factors << Utils.multiply_basis(x, y, source)
      end
    end

    dc = factors.first
    ac = factors[1..]?

    String.build do |buffer|
      size_flag = (x_components - 1) + (y_components - 1) * 9
      Base83.encode(buffer, size_flag, 1)

      if ac && !ac.empty?
        # A implementação de referência usa o maior valor ABSOLUTO entre os
        # canais (fabsf). O `max_of(&.max)` original pegava o maior valor com
        # sinal: quando o AC dominante era negativo, a escala saía pequena e os
        # coeficientes saturavam em 0..18 -> hash diferente dos decoders oficiais.
        actual_maximum_value = ac.max_of do |factor|
          Math.max(factor[0].abs, Math.max(factor[1].abs, factor[2].abs))
        end
        quantised_maximum_value = (actual_maximum_value * 166 - 0.5).floor.clamp(0.0, 82.0).to_i
        maximum_value = (quantised_maximum_value + 1) / 166
        Base83.encode(buffer, quantised_maximum_value, 1)
      else
        maximum_value = 1.0
        Base83.encode(buffer, 0, 1)
      end

      Base83.encode(buffer, Utils.encode_dc(*dc), 4)
      # ameba:disable Naming/BlockParameterName
      ac.try &.each do |c|
        Base83.encode(buffer, Utils.encode_ac(*c, maximum_value), 2)
      end
    end
  end
end
