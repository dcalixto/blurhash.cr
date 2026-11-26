require "./spec_helper"

describe Blurhash do
  describe ".components" do
    it "returns a tuple with {x, y} components" do
      Blurhash.components("U~TSUA~q~q~q~q~q~q~q~q~q~q~q~q~q~q~q").should eq({4, 4})
      Blurhash.components("LFE.@D9F01_2%L%MIVD*9Goe-;WB").should eq({4, 3})
      Blurhash.components("00TSUA").should eq({1, 1})
    end

    it "returns nil for invalid strings" do
      Blurhash.components("foo").should be_nil
      Blurhash.components("").should be_nil
    end
  end

  describe ".encode" do
    it "properly encodes simple PNG images" do
      Blurhash.encode(4, 4, fixture_path("1x1.png"))
        .should eq("U~TSUA~q~q~q~q~q~q~q~q~q~q~q~q~q~q~q")

      Blurhash.encode(4, 3, fixture_path("white.png"))
        .should eq("L2TSUA~qfQ~q~qj[fQj[fQfQfQfQ")

      Blurhash.encode(4, 3, fixture_path("black.png"))
        .should eq("L00000fQfQfQfQfQfQfQfQfQfQfQ")
    end

    # Vetores gerados com a implementação de referência (woltapp/blurhash em C)
    # a partir destes mesmos PNGs — é o que os decoders oficiais (Dart/JS)
    # esperam. O shard original errava a normalização dos componentes (0, y>0)
    # e produzia hashes diferentes dos oficiais.
    it "matches the reference implementation for PNG fixtures" do
      Blurhash.encode(4, 3, fixture_path("img", "img1.png"))
        .should eq("LLHLh[oL2xkVt.oLaeR*%fkCMxnj")

      Blurhash.encode(4, 3, fixture_path("img", "img2.png"))
        .should eq("LHE.;hc[^6+;@-5c,1J5@[oY[RA_")

      Blurhash.encode(4, 3, fixture_path("img", "img3.png"))
        .should eq("L7PZfS-o.A?w~qt7t7WC%%o#H=R4")

      Blurhash.encode(4, 3, fixture_path("img", "img4.png"))
        .should eq("LKO2:N-pTw=_^0VeVZRi};RPxuwG")
    end

    it "encodes PNG and raw pixels identically" do
      expected = "LjF={s3Ba|xuuwRnfQnSf7fQfQfQ"

      Blurhash.encode(4, 3, fixture_path("gradient.png")).should eq(expected)
      Blurhash.encode(4, 3, gradient_rgb, 8, 8).should eq(expected)
    end

    it "ignores the alpha channel on RGBA buffers" do
      rgba = Bytes.new(8 * 8 * 4) do |i|
        idx = i % 4
        idx == 3 ? 200_u8 : gradient_rgb[i - (i // 4)]
      end

      Blurhash.encode(4, 3, rgba, 8, 8, 4).should eq("LjF={s3Ba|xuuwRnfQnSf7fQfQfQ")
    end

    it "raises when the buffer does not match the dimensions" do
      expect_raises(ArgumentError, /Expected/) do
        Blurhash.encode(4, 3, Bytes.new(10), 8, 8)
      end

      expect_raises(ArgumentError, /Channels/) do
        Blurhash.encode(4, 3, Bytes.new(8 * 8 * 2), 8, 8, 2)
      end

      expect_raises(ArgumentError, /positive/) do
        Blurhash.encode(4, 3, Bytes.new(0), 0, 0)
      end
    end

    it "raises on unsupported file types" do
      expect_raises(ArgumentError, "Missing file extension") do
        Blurhash.encode(1, 1, fixture_path("invalid"))
      end

      expect_raises(ArgumentError, /not supported/) do
        Blurhash.encode(1, 1, fixture_path("invalid.foo"))
      end

      expect_raises(ArgumentError, /PNG only/) do
        Blurhash.encode(1, 1, fixture_path("photo.jpg"))
      end
    end
  end
end
