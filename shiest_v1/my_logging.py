from colorama import Fore, Style

# Color Constants
MAGENTA = Fore.MAGENTA + Style.BRIGHT
CYAN = Fore.CYAN + Style.BRIGHT
GREEN = Fore.GREEN + Style.BRIGHT
YELLOW = Fore.YELLOW + Style.BRIGHT
RED = Fore.RED + Style.BRIGHT
BLUE = Fore.BLUE + Style.BRIGHT
WHITE = Fore.WHITE + Style.BRIGHT
RESET = Style.RESET_ALL

# Emoji Constants
SUCCESS_EMOJI = "💪"
INFO_EMOJI = "🥷"
WARNING_EMOJI = "😈"
ERROR_EMOJI = "😤"
DEBUG_EMOJI = "🐍"
GOON_EMOJI = "🥶"
IP_EMOJI = "💸"
ROCKET_EMOJI = "🚀"
CLEAN_EMOJI = "🧹"
SERVER_EMOJI = "🔥"

def success(msg: str):
    print(f"{GREEN}{SUCCESS_EMOJI} {msg}{RESET}")

def info(msg: str):
    print(f"{CYAN}{INFO_EMOJI} {msg}{RESET}")

def warning(msg: str):
    print(f"{YELLOW}{WARNING_EMOJI} {msg}{RESET}")

def error(msg: str):
    print(f"{RED}{ERROR_EMOJI} {msg}{RESET}")

def debug(msg: str):
    from constants import VERBOSE
    if VERBOSE:
        print(f"{BLUE}{DEBUG_EMOJI} {msg}{RESET}")