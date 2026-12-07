import base64
import os
import urllib.error
import urllib.request

from robot.api import logger


class ViperFirmware(object):
    """ViperFirmware is a Robot Framework library for the firmware of a campaign.

    The DUT upgrades itself: the AMP builds the URL ``http://<server>/<image>``
    and pulls the image from there. The port of that URL is 80, the server
    address has to be a bare IP, and the image has to sit in the document
    root of that server. See images/README.md.

    So the campaign has two halves:

    - the images sit in the local directory ``images/`` and are named the way
      the build named them
    - the images are put on the firmware server before the first upgrade item
      runs, so that the DUT finds them

    | Control PC (Robot) | --HTTP PUT--> | firmware server | --HTTP--> | DUT |

    The upload is a PUT to the very URL the DUT asks for, so the file lands
    where the DUT looks for it. The server of this bench takes an anonymous
    upload; the credentials are only sent when they are filled in.
    """

    def local_images(self, image_dir, names):
        """Check the images of the campaign in the local directory.

        Returns the list of the files that are there, with their size. A file
        that is missing is reported, not raised: the caller decides whether a
        missing image is an error.

        ``image_dir:``  the local directory, e.g. ``images``
        ``names:``      the names of the images, e.g. a list of file names
        """
        found = []
        for name in names:
            path = os.path.join(image_dir, name)
            if not os.path.isfile(path):
                logger.write(f"the firmware image is not in {image_dir}: {name}", 'WARN')
                continue
            size = os.path.getsize(path)
            logger.write(f"the firmware image is there: {path} ({size} bytes)", 'INFO')
            found.append({'name': name, 'path': path, 'size': size})
        return found

    @staticmethod
    def _url(server, name):
        """The URL the DUT asks for. An IPv6 address has to be written in
        brackets in a URL (http://[2001:...]/image); an IPv4 address does
        not take them. The bench firmware server lives on IPv6."""
        host = f"[{server}]" if ':' in server else server
        return f"http://{host}/{name}"

    def is_on_server(self, server, name, size, timeout=30):
        """Check whether the server already carries an image, from the control
        machine: the same path the upload takes.

        Returns True when the server answers 200 and the size it reports for
        the file is the size of the local one. A partial upload answers 200
        with a smaller file, so it is not taken for the whole image.

        ``server:``    the address of the firmware server
        ``name:``      the name of the image, as the DUT asks for it
        ``size:``      the size of the local file, in bytes
        ``timeout:``   the timeout of the request in seconds
        """
        url = self._url(server, name)
        try:
            request = urllib.request.Request(url, method='HEAD')
            with urllib.request.urlopen(request, timeout=timeout) as answer:
                remote = answer.headers.get('Content-Length')
                same_size = remote is not None and int(remote) == size
                logger.write(
                    f"{url} is on the server ({answer.status}, {remote} bytes)", 'INFO')
                return answer.status == 200 and same_size
        except urllib.error.HTTPError as error:
            logger.write(f"{url} is not on the server ({error.code})", 'INFO')
            return False
        except Exception as error:  # URLError, timeout, connection refused
            logger.write(f"{url} could not be checked: {error}", 'WARN')
            return False

    def upload(self, server, files, user='', password='', timeout=1800):
        """Put the images on the firmware server.

        An image the server already carries (same size, checked with a HEAD
        from the control machine) is not uploaded again: the images are about
        288 MB, and the environment check runs before every campaign.

        ``server:``    the address of the firmware server, e.g. 172.21.48.86
        ``files:``     the list of the local files, as returned by
                       ``local_images``
        ``user:``      the user of the server, empty for an anonymous upload
        ``password:``  the password of that user
        ``timeout:``   the timeout of the request in seconds. An image is
                       about 288 MB, so it needs a generous one.
        """
        for entry in files:
            url = self._url(server, entry['name'])
            if self.is_on_server(server, entry['name'], entry['size']):
                logger.write(
                    f"{url} is already on the server, the upload is skipped", 'INFO')
                continue
            logger.write(f"uploading {entry['path']} to {url}", 'INFO')
            with open(entry['path'], 'rb') as image:
                request = urllib.request.Request(url, data=image, method='PUT')
                request.add_header('Content-Length', str(entry['size']))
                if user:
                    token = base64.b64encode(
                        f"{user}:{password}".encode()).decode()
                    request.add_header('Authorization', f'Basic {token}')
                with urllib.request.urlopen(request, timeout=timeout) as answer:
                    logger.write(
                        f"uploaded {url} ({answer.status})", 'INFO')
        return True
