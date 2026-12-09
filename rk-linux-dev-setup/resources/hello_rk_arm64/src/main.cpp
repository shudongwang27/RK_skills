#include <iostream>
#include <sys/utsname.h>

int main() {
    struct utsname info {};
    if (uname(&info) == 0) {
        std::cout << "Hello RK3588/RK3566! Running on: "
                  << info.sysname << " " << info.release
                  << " (" << info.machine << ")" << std::endl;
    } else {
        std::cout << "Hello RK3588/RK3566!" << std::endl;
    }
    return 0;
}
