# 性能测试指令 — bilibili-capture

## 口径

性能 NFR(NFR-P1/P2/P3,u2/u3)验证=code review 断言+用户眼验,无自动化性能套件(单人本地工具,无性能 SLA 需求)。

- u2 NFR-P1/P3:渲染零出网零 IO(评审已核 diff);滚动眼验。
- u3 NFR-P1:懒加载零常驻 WebView(评审已核门控+销毁);Activity Monitor 眼验。
- u3 NFR-P2:播放启动 <3s(网络正常)——用户眼验。

## 不做

性能压测/基准(需求无此面;发明即过度设计)。
