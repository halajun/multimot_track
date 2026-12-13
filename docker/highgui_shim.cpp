// Headless replacement for the OpenCV HighGUI calls used by MultMotTracking.
//
// The tracker opens several cv::imshow windows and blocks in cv::waitKey(0)
// after every frame, so it cannot run without a display and a keyboard.
// This library is loaded with LD_PRELOAD and overrides those calls:
//   - cv::namedWindow / cv::destroyAllWindows do nothing,
//   - cv::waitKey returns immediately (-1, "no key pressed"),
//   - cv::imshow writes the image to $MMT_OUT_DIR/<window>_<NNN>.png when
//     MMT_OUT_DIR is set (otherwise the image is dropped).
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <mutex>
#include <string>

#include <opencv2/core/core.hpp>
#include <opencv2/imgcodecs.hpp>

namespace {
std::mutex g_mutex;
std::map<std::string, int> g_counter;

std::string Sanitize(const std::string &name)
{
    std::string out;
    for (char c : name)
        out += std::isalnum(static_cast<unsigned char>(c)) ? c : '_';
    return out.substr(0, 60);
}
}  // namespace

namespace cv {

void namedWindow(const String &, int) {}

void destroyAllWindows() {}

int waitKey(int) { return -1; }

void imshow(const String &winname, InputArray mat)
{
    const char *dir = std::getenv("MMT_OUT_DIR");
    if (dir == nullptr || *dir == '\0')
        return;
    std::string key = Sanitize(std::string(winname.c_str()));
    int idx;
    {
        std::lock_guard<std::mutex> lock(g_mutex);
        idx = g_counter[key]++;
    }
    char suffix[16];
    std::snprintf(suffix, sizeof(suffix), "_%03d.png", idx);
    imwrite(std::string(dir) + "/" + key + suffix, mat);
}

}  // namespace cv
