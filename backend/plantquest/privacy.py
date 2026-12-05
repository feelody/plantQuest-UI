"""One policy source for the native reader and compatibility web pages."""
import html

CHILD_POLICY_VERSION = "2026-10-31"

def document(settings,kind="general"):
    child=kind=="children"
    sections=[
        {"heading":"一、信息处理范围与用途","paragraphs":[
            "账号服务：处理注册邮箱、密码哈希和登录凭证，用于验证邮箱、登录、找回密码与维护账号安全。密码不以明文保存。",
            "个人资料：保存用户设置的昵称、预设头像及手动填写的市级城市。城市用于匹配植物观察节律；无需提供精确位置、姓名、生日、身份证或学校信息。",
            "进度同步：保存花园布局、积分、库存、植物档案、任务进度和观察文字，用于恢复进度与跨设备使用。离线操作先保存于设备，联网后自动同步；迁移已有本地资料需另行确认。"]},
        {"heading":"二、设备权限与可选功能","paragraphs":[
            "拍摄植物照片时申请相机权限，选择图片时使用系统图片选择器。相关权限按使用场景申请，可通过设备系统设置管理。拒绝权限不会开启相应拍摄或选图功能。",
            "观察照片当前不随花园进度上传；服务器照片备份、自定义头像上传及 iCloud 备份尚未启用。后续如新增可选处理功能，将在启用前单独告知并请求相应授权。"]},
        {"heading":"三、第三方服务与对外提供","paragraphs":[
            "阿里云：提供服务器与数据库基础设施，承载账号资料及花园同步数据。",
            "Resend：提供账号邮件投递服务，处理收件邮箱、验证码或确认链接及必要邮件内容。不向邮件服务提供花园存档、观察文字或照片。账号资料的境内保存范围不包含邮件投递服务商及收件邮箱服务商的独立处理环节。",
            "账号资料默认仅本人可访问。当前没有面向其他用户公开儿童资料或观察照片的功能。不会因阅读本政策而启用新的第三方授权。"]},
        {"heading":"四、保存期限与安全措施","paragraphs":[
            "账号及花园主要资料保存在中国境内阿里云服务器，账号使用期间保存实现服务目的所需的信息。采用 HTTPS 传输、密码哈希、敏感字段加密、访问控制及账号隔离等保护措施。",
            "邮箱验证码十分钟内有效且仅可使用一次；失败尝试及发送频率受到限制。验证码哈希在过期约二十四小时后清理，邮件投递成功后清除本服务队列中的邮件正文。",
            "注销或撤回儿童授权后，立即撤销会话并删除主要云端资料与存档；媒体如存在，由后台重试清理。加密备份保留七天后轮换；保留必要的加密删除记录，恢复备份时继续执行删除，避免已删除资料重新可用。"]},
        {"heading":"五、不满十四周岁用户的保护","paragraphs":[
            "儿童创建云端账号前，请由父母或其他监护人阅读《儿童隐私保护指引》，并主动确认。确认选项默认不勾选，可选择“暂不开启”。未确认前不创建儿童云端账号。",
            "仅使用一个注册邮箱，不要求第二个监护人邮箱。确认后仍需验证注册邮箱，才会启用账号与自动同步。系统记录授权时间、指引版本、声明方式与关联账号。邮箱验证用于确认邮箱归属，不代表已核实年龄或监护关系。"]},
        {"heading":"六、查阅、更正、撤回与删除","paragraphs":[
            "可在“账号与隐私”查看及修改个人资料，查看同步状态、退出登录或注销账号。儿童授权记录及撤回入口位于“儿童隐私授权”。",
            "撤回儿童授权需要输入当前账号密码并再次确认；撤回会停止云端服务、注销账号，删除云端资料及本机该账号缓存。迁移前保留的原始本地备份由用户自行管理。退出登录与注销账号的效果不同，请以操作前的确认说明为准。",
            "也可通过下述隐私联系邮箱提出查阅、复制、更正、删除、撤回或投诉请求。处理涉及账号资料的请求前，将核验账号归属；请勿在来信中提供密码或验证码。"]},
        {"heading":"七、政策更新与联系","paragraphs":[
            "本政策适用于当前探植记测试版本。处理目的、方式或信息范围发生实质变化时，将重新告知并在需要时取得同意。阅读或关闭政策页面本身不构成同意。",
            "隐私联系邮箱："+(settings.support_email or "尚未配置"),
        ]},
    ]
    if settings.operator_name:
        sections[-1]["paragraphs"].append("运营主体："+settings.operator_name)
    if child:
        sections[4]["heading"]="五、监护人同意与儿童账号"
    return dict(kind=kind,title="儿童隐私保护指引" if child else "隐私政策",
                version=CHILD_POLICY_VERSION if child else settings.policy_version,revisionDate="2026-11-02",
                introduction="请父母或其他监护人阅读并决定是否允许不满十四周岁的儿童使用云端账号。以下说明儿童个人信息的处理范围、用途、保存及权利行使方式。" if child else "探植记尊重并保护个人信息。本政策说明账号与花园服务处理的信息、使用目的、安全措施及用户管理个人信息的方式。",
                sections=sections)

def render_html(policy):
    escape=html.escape
    body="".join("<section><h2>"+escape(s["heading"])+"</h2>"+"".join("<p>"+escape(p)+"</p>" for p in s["paragraphs"])+"</section>" for s in policy["sections"])
    return '<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>探植记 · '+escape(policy["title"])+'''</title><style>body{margin:0;background:#fff9ed;color:#103d4b;font:16px/1.85 -apple-system,BlinkMacSystemFont,sans-serif}main{max-width:640px;margin:auto;padding:32px 24px 64px}h1{font-size:28px}h2{font-size:19px;margin-top:28px}p{white-space:pre-wrap;overflow-wrap:anywhere}.meta{color:#57767a;font-size:13px}</style><main><p class="meta">探植记 · 个人信息保护</p><h1>'''+escape(policy["title"])+"</h1><p class=\"meta\">授权版本："+escape(policy["version"])+" · 文本修订："+escape(policy["revisionDate"])+"</p><p>"+escape(policy["introduction"])+"</p>"+body+"</main></html>"
