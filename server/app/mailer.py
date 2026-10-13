"""SMTP 邮件发送（QQ 邮箱等）。

同步阻塞调用，FastAPI 的 def 端点在线程池中执行，不会阻塞事件循环。
"""

import logging
import smtplib
from email.header import Header
from email.mime.text import MIMEText
from email.utils import formataddr

from config import Settings

logger = logging.getLogger(__name__)


def smtp_configured(settings: Settings) -> bool:
    """SMTP 三要素（主机 / 账号 / 授权码）齐全时才真实发信。"""
    return bool(settings.smtp_host and settings.smtp_user and settings.smtp_pass)


def send_code_email(settings: Settings, to_email: str, code: str) -> None:
    """通过 SMTP 发送验证码邮件，失败抛出异常由调用方处理。"""
    subject = '黄河记忆邮箱验证码'
    body = (
        f'您正在使用「黄河记忆」App，本次验证码为：\n\n'
        f'    {code}\n\n'
        f'验证码 5 分钟内有效。如非本人操作，请忽略本邮件。'
    )
    message = MIMEText(body, 'plain', 'utf-8')
    message['Subject'] = Header(subject, 'utf-8')
    message['From'] = formataddr((str(Header('黄河记忆', 'utf-8')), settings.smtp_user))
    message['To'] = to_email
    if settings.smtp_use_ssl:
        client = smtplib.SMTP_SSL(settings.smtp_host, settings.smtp_port, timeout=10)
    else:
        client = smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=10)
    try:
        client.login(settings.smtp_user, settings.smtp_pass)
        client.sendmail(settings.smtp_user, [to_email], message.as_string())
        logger.info('code email sent to %s via %s', to_email, settings.smtp_host)
    finally:
        try:
            client.quit()
        except Exception:  # noqa: BLE001
            pass
