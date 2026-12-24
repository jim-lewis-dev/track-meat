import java.awt.image.BufferedImage;
import java.io.File;
import javax.imageio.ImageIO;

class VerifyIcon {
    public static void main(String[] args) throws Exception {
        BufferedImage expected = ImageIO.read(new File(args[0]));
        BufferedImage actual = ImageIO.read(new File(args[1]));
        int width = expected.getWidth(), height = expected.getHeight();
        if (width != actual.getWidth() || height != actual.getHeight())
            throw new IllegalArgumentException("Launcher icon dimensions changed");
        for (int y = 0; y < height; y++) {
            for (int x = 0; x < width; x++) {
                int a = expected.getRGB(x, y), b = actual.getRGB(x, y);
                // AAPT may discard hidden RGB when both pixels have zero alpha.
                if (a != b && ((a | b) >>> 24) != 0)
                    throw new IllegalArgumentException("Different icon pixel at " + x + "," + y);
            }
        }
        System.out.println("All visible pixels and alpha values match the Android launcher resource.");
    }
}
