#include <iostream>
#include <fstream>
#include <string>
#include <filesystem>
#include <limits>
#include <cstdlib>
#include <vector>

#include <windows.h>
#include <conio.h>

using namespace std;

int times = 3;
int admin_choose = -1;
int choose = -1;
int safe_choose = -1;
int sc_cin = -1;
int need_use_int = -1;
string recover = "";
string password = "";
string inputpwd;
string inputrec;
string Path = "C:/Path/WindowsRecTB/";
string Path_logo = Path + "/logos/";
string tmp;
string need_use;
bool safe_mode = false;
bool will_lock = true;
bool need_pass = true;

/* ================== TUI 菜单选择器 ================== */
int menu_select(const vector<string>& options, int start = 0) {
    int idx = start;
    int n = (int)options.size();

    HANDLE h = GetStdHandle(STD_OUTPUT_HANDLE);
    CONSOLE_CURSOR_INFO ci;
    GetConsoleCursorInfo(h, &ci);
    ci.bVisible = FALSE;
    SetConsoleCursorInfo(h, &ci);

    CONSOLE_SCREEN_BUFFER_INFO info;
    GetConsoleScreenBufferInfo(h, &info);
    short startY = info.dwCursorPosition.Y;
    short startX = info.dwCursorPosition.X;

    auto draw = [&]() {
        for (int i = 0; i < n; i++) {
            COORD pos = { startX, (short)(startY + i) };

            CONSOLE_SCREEN_BUFFER_INFO bi;
            GetConsoleScreenBufferInfo(h, &bi);
            WORD oldAttr = bi.wAttributes;

            WORD attr = oldAttr;
            if (i == idx) {
                // 交换前景/背景色 => 反色高亮
                attr = (WORD)(((oldAttr & 0x000F) << 4) | ((oldAttr & 0x00F0) >> 4));
            }

            DWORD written;
            FillConsoleOutputCharacter(h, ' ', 80, pos, &written);
            FillConsoleOutputAttribute(h, attr, 80, pos, &written);

            SetConsoleCursorPosition(h, pos);
            SetConsoleTextAttribute(h, attr);
            cout << (i == idx ? " > " : "   ") << options[i];
            cout.flush();
            SetConsoleTextAttribute(h, oldAttr);
        }
    };

    draw();

    int result = -1;
    while (true) {
        int c = _getch();
        if (c == 0 || c == 224) {          // 功能键前缀
            int c2 = _getch();
            if (c2 == 72)      idx = (idx - 1 + n) % n;   // ↑
            else if (c2 == 80) idx = (idx + 1) % n;       // ↓
            else continue;
            draw();
        }
        else if (c == 13) { result = idx; break; }        // Enter
        else if (c == 27) { result = -1;  break; }        // ESC
    }

    ci.bVisible = TRUE;
    SetConsoleCursorInfo(h, &ci);

    COORD pos = { startX, (short)(startY + n) };
    SetConsoleCursorPosition(h, pos);

    return result;
}

/* ================== 以下函数保持原样 ================== */
void show_logo(){
    filesystem::create_directories(Path_logo);
    ifstream setupfile((Path_logo+"sys.txt").c_str());
    getline(setupfile, need_use);
    need_use_int = 20;
    setupfile.close();
    for (int i = 1; i <= need_use_int; i++){
        ifstream setupfile((Path_logo+"startup."+to_string(i)+".dat").c_str());
        system("cls");
        while(getline(setupfile, need_use)){
            if(need_use == "EOF") break;
            cout << need_use << endl;
        }
        setupfile.close();
        Sleep(50);
    }
    system("cls");
}

bool getpwd(){
    password = "";
    recover = "";
    filesystem::create_directories(Path);
    ifstream pwdfile((Path+"pwd.txt").c_str());
    ifstream setfile((Path+"set.txt").c_str());
    if((setfile.is_open())){
        getline(setfile, tmp);
        getline(setfile, need_use);
        if(need_use=="never") will_lock = false;
        else times = stoi(need_use);

        getline(setfile, tmp);
        getline(setfile, need_use);
        safe_mode = (need_use == "1");

        getline(setfile, tmp);
        getline(setfile, need_use);
        need_pass = (need_use == "1");

        if(need_pass){
            if(pwdfile.is_open()){
                getline(pwdfile, tmp);
                getline(pwdfile, password);
                getline(pwdfile, tmp);
                getline(pwdfile, recover);
                pwdfile.close();
                setfile.close();
                return true;
            }
            pwdfile.close();
            setfile.close();
            return false;
        }
        pwdfile.close();
        setfile.close();
        return true;
    }
    return false;
}

bool reco(){
    if(!need_pass) return true;
    cout << "请输入恢复代码：";
    cin >> inputrec;
    if(inputrec == recover){
        cout << "恢复代码正确！" << endl;
        return true;
    }
    else{
        cout << "恢复代码错误！" << endl;
        return false;
    }
}

bool safe(){
    cout << "Windows恢复工具箱" << endl;
    cout << "[sf_mo]   Reading safety file..." << endl;
    if(!need_pass) {
        cout << "[sf_mo]   Verification successful!" << endl;
        cout << "按任意键进入......" << endl;
        system("pause > nul");
        return true;
    }
    if(filesystem::exists(Path+"try.lock.txt")){
        cout << "[sf_mo]   Verification failed! Performing a second check..." << endl;
        cout << "Two-step verification results:" << endl;
        cout << "Safe mode: [" << (safe_mode?"on":"off") << "];" << endl;
        cout << "Recovery code enabled: [" << (safe_mode?"off":"on") << "];" << endl;
        if(safe_mode){
            cout << "由于安全模式已激活，无法执行恢复程序/(ㄒoㄒ)/~~";
            system("pause");
            return false;
        }
        cout << "检测到上次尝试次数过多！" << endl;
        cout << "即将进入恢复程序" << endl;
        if(reco()){
            remove((Path+"try.lock.txt").c_str());
            cout << "恢复成功！欢迎回来！" << endl;
            return true;
        }
        else{
            cout << "恢复代码错误！" << endl;
            return false;
        }
    }
    while (true){
        cout << "请输入密码：";
        cin >> inputpwd;
        if(inputpwd == password){
            cout << "密码正确！" << endl;
            return true;
        }
        else{
            times--;
            cout << "密码错误！";
            if(will_lock) cout << "还剩" << times << "次机会。";
            else cout << "由于禁用了锁定设置，故不会自动锁定。";
            cout << endl;
            if(times <= 0){
                ofstream lockfile((Path+"try.lock.txt").c_str());
                lockfile << "由于密码错误，尝试次数过多，文件安全控制的单元已将其锁定" << endl;
                lockfile << "需要输入恢复代码进行解锁" << endl;
                lockfile << "如果您认为这是误锁，请删除此文件。" << endl;
                lockfile.close();
                cout << "尝试次数过多！" << endl;
                if(reco()){
                    remove((Path+"try.lock.txt").c_str());
                    cout << "恢复成功！欢迎回来！" << endl;
                    return true;
                }
                else{
                    cout << "恢复代码错误！" << endl;
                    return false;
                }
            }
        }
    }
}

void safe_cin(){
    if(!(cin >> sc_cin)){
        cin.clear();
        cin.ignore(numeric_limits<streamsize>::max(), '\n');
        cout << "输入无效，请重新输入。" << endl;
        sc_cin = -1;
    }
}

void verify_getpwd(){
    if(not getpwd()){
        cout << "[error]   Cannot read any password information!" << endl;
        cout << "[warning] Please check the file: " << (Path+"pwd.txt") << "." << endl;
        cout << "[warning] If the file does not exist, please create it and put in your password." << endl;
        cout << "[notice]  The password file format is as follows:" << endl;
        cout << "[notice]  ***************" << endl;
        cout << "[notice]  Program password:" << endl;
        cout << "[notice]  <your_password>" << endl;
        cout << "[notice]  Recovery code:" << endl;
        cout << "[notice]  <your_code>" << endl;
        cout << "[notice]  ***************" << endl;
        cout << "[notice]  The set file format is as follows:" << endl;
        cout << "[notice]  ***************" << endl;
        cout << "[notice]  Try limit:" << endl;
        cout << "[notice]  <your_limit>" << endl;
        cout << "[notice]  Safe mode:" << endl;
        cout << "[notice]  <0 or 1>" << endl;
        cout << "[notice]  Need password:" << endl;
        cout << "[notice]  <0 or 1>" << endl;
        cout << "[notice]  ***************" << endl;
        cout << "[notice]  If you have any questions, please contact the developer." << endl;
        cout << "Please check the above information and restart the program after fixing the issue." << endl;
        system("pause > nul");
        exit(1);
    }
}

void fun__write_back(){
    ofstream setfile((Path+"set.txt").c_str());
    setfile << "try_times:" << endl;
    setfile << (will_lock ? to_string(times) : "never") << endl;
    setfile << "safe_mode:" << endl;
    setfile << (safe_mode ? "1" : "0") << endl;
    setfile << "need_pass:" << endl;
    setfile << (need_pass ? "1" : "0") << endl;
    setfile.close();
}

/* ================== 密码重置工具（TUI 版） ================== */
void fun_pwdreset(){
    vector<string> menu = {
        "启用内置管理员",
        "禁用内置管理员",
        "重置用户密码",
        "重置内置管理员密码",
        "退出"
    };

    while (true) {
        system("cls");
        cout << "==============================" << endl;
        cout << "       密码重置工具" << endl;
        cout << "==============================" << endl;
        cout << "  使用 ↑ ↓ 选择，Enter 确认，ESC 返回" << endl;
        cout << endl;

        int sel = menu_select(menu, 0);
        if (sel < 0 || sel == 4) return;

        cout << endl;
        cout << "------------------------------" << endl;

        switch (sel) {
            case 0: {
                cout << "正在启用内置管理员。。。" << endl;
                system("net user administrator /active:yes");
                cout << "启用成功！" << endl;
                break;
            }
            case 1: {
                cout << "正在禁用内置管理员。。。" << endl;
                system("net user administrator /active:no");
                cout << "禁用成功！" << endl;
                break;
            }
            case 2: {
                string username;
                cout << "请输入用户名：";
                cin >> username;
                cout << "正在重置用户密码。。。" << endl;
                system(("net user " + username + " *").c_str());
                cout << "重置成功！" << endl;
                break;
            }
            case 3: {
                cout << "正在重置内置管理员密码。。。" << endl;
                system("net user administrator *");
                cout << "重置成功！" << endl;
                break;
            }
        }

        cout << endl << "按任意键继续..." << endl;
        _getch();
    }
}

/* ================== 设置（TUI 版） ================== */
void fun_setting(){
    vector<string> menu = {
        "设置尝试次数限制",
        "设置是否为安全模式",
        "设置是否需要密码",
        "退出"
    };

    while (true) {
        system("cls");
        cout << "==============================" << endl;
        cout << "           设  置" << endl;
        cout << "==============================" << endl;
        cout << "当前状态：" << endl;
        cout << "  次数限制 : " << (will_lock ? to_string(times) : "never(不锁定)") << endl;
        cout << "  安全模式 : " << (safe_mode ? "on" : "off") << endl;
        cout << "  需要密码 : " << (need_pass ? "on" : "off") << endl;
        cout << "------------------------------" << endl;
        cout << "  使用 ↑ ↓ 选择，Enter 确认，ESC 返回" << endl;
        cout << endl;

        int sel = menu_select(menu, 0);
        if (sel < 0 || sel == 3) return;

        cout << endl;
        cout << "------------------------------" << endl;

        switch (sel) {
            case 0: {
                cout << "请输入尝试次数限制（输入 never 可禁用自动锁定）：";
                string input;
                cin >> input;
                if (input == "never") {
                    will_lock = false;
                } else {
                    try {
                        times = stoi(input);
                        will_lock = true;
                    } catch (...) {
                        cout << "输入无效！" << endl;
                        break;
                    }
                }
                fun__write_back();
                cout << "设置成功！" << endl;
                break;
            }
            case 1: {
                cout << "请输入是否为安全模式（1为是，0为否）：";
                safe_cin();
                safe_mode = (sc_cin != 0);
                fun__write_back();
                cout << "设置成功！" << endl;
                break;
            }
            case 2: {
                cout << "请输入是否需要密码（1为是，0为否）：";
                safe_cin();
                need_pass = (sc_cin != 0);
                fun__write_back();
                cout << "设置成功！" << endl;
                break;
            }
        }

        cout << endl << "按任意键继续..." << endl;
        _getch();
    }
}

/* ================== 主程序（TUI 主菜单） ================== */
int main(){
    system("chcp 65001 > nul");
    system("cls");

    /*
    show_logo();
    verify_getpwd();
    if(safe()){ ... } else { ... }
    */

    vector<string> mainMenu = {
        "启动文件资源管理器",
        "启动伪文件资源管理器",
        "启动CMD",
        "启动Windows PowerShell",
        "启动任务管理器",
        "启动注册表编辑器",
        "启动组策略编辑器",
        "启动密码重置工具",
        "启动设置",
        "退出"
    };

    while (true) {
        system("cls");
        cout << "==============================" << endl;
        cout << "   欢迎使用 Windows 安全工具箱" << endl;
        cout << "==============================" << endl;
        cout << "  使用 ↑ ↓ 选择，Enter 确认，ESC 退出" << endl;
        cout << endl;

        int sel = menu_select(mainMenu, 0);
        if (sel < 0 || sel == 9) break;

        cout << endl;
        cout << "------------------------------" << endl;

        switch (sel) {
            case 0: {
                cout << "正在启动文件资源管理器。。。" << endl;
                system("start C:/Windows/explorer.exe");
                cout << "启动成功！" << endl;
                break;
            }
            case 1: {
                cout << "正在启动伪文件资源管理器。。。" << endl;
                system("start C:/Unlocker/BFE.exe");
                cout << "启动成功！" << endl;
                break;
            }
            case 2: {
                cout << "正在启动CMD。。。" << endl;
                system("C:/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -c start C:/Windows/System32/cmd.exe");
                cout << "启动成功！" << endl;
                break;
            }
            case 3: {
                cout << "正在启动Windows PowerShell。。。" << endl;
                system("start C:/Windows/System32/WindowsPowerShell/v1.0/powershell.exe");
                cout << "启动成功！" << endl;
                break;
            }
            case 4: {
                cout << "正在启动任务管理器。。。" << endl;
                system("start C:/Windows/System32/taskmgr.exe");
                cout << "启动成功！" << endl;
                break;
            }
            case 5: {
                cout << "正在启动注册表编辑器。。。" << endl;
                system("start C:/Windows/regedit.exe");
                cout << "启动成功！" << endl;
                break;
            }
            case 6: {
                cout << "正在启动组策略编辑器。。。" << endl;
                system("start C:/Windows/System32/gpedit.msc");
                cout << "启动成功！" << endl;
                break;
            }
            case 7: {
                fun_pwdreset();
                break;
            }
            case 8: {
                fun_setting();
                break;
            }
        }

        cout << endl << "按任意键返回主菜单..." << endl;
        _getch();
    }

    cout << "感谢使用，再见！" << endl;
    return 0;
}