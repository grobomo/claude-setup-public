# Lesson: a side-channel write (master log) must swallow every error so the main signal still goes (#2898)
Topics: pain

Wrap the extra write in try/except BaseException and run it before the real action. Test it by making the log path unwritable (a file where a dir should be) and checking the main signal still fires. **Lesson:** tools without a .py name load with importlib SourceFileLoader.
