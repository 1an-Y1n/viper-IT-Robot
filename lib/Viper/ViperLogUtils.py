def redact_ssh_setting(ssh_setting):
    setting = dict(ssh_setting)
    if "password" in setting:
        setting["password"] = "<redacted>"
    return setting
